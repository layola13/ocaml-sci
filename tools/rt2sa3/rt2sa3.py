#!/usr/bin/env python3
"""rt -> sa3 transpiler v1 (xiaomao, 2027-01-02).

Target surface is BEAR's sa3 expander (tools/sa3, sa3=4de2a0a):
SA2 sugar + default-immutable let / let mut, expands to plain SA,
zero new semantics, SA itself untouched.

v1 supported Rattle subset (integer scalar core):
  fn name(p: i64, ...) -> i64 { ... }   (also i32/u32/u64/usize/bool)
  let [mut] x [: ty] = expr;   const K: ty = expr;
  x = expr;  x +=/-=/*= expr;  return [expr];  tail expression
  if expr { } else if expr { } else { }   while expr { }
  loop { } (statement; also let/assign/return/tail expression with
  break value), for [mut] i in a..b / a..=b (bounds evaluated once,
  continue increments first), break [expr]; continue;
  calls to defined fns; int/bool literals
  unary - ! ; binary + - * / % << >> & ^ | < <= > >= == !=
  short-circuit && || (batch2 fam1): true short-circuit lowering --
  rhs pre-statements (calls etc.) are emitted inside a conditional
  `if` block, never hoisted unconditionally; result normalised 0/1.
  if/while conditions may contain calls/&&/||: if hoists its pre
  once before the branch, while re-evaluates via `while 1` +
  cond-check break at the top of every iteration (continue jumps
  back to that check, so the condition is re-evaluated).

fam8 (rt-sa3 batch2): cast `e as T`, compound assign expansion,
if-expression. Casts: i64/usize/u64/isize identity, bool normalised
to 0/1, u8/u16/u32 truncation mask, i8/i16/i32 sign extension via
((e & mask) ^ sign) - sign (no shift, so SA shr semantics are not
guessed); f32/f64, pointer and reference casts are loud rejects.
Compound /= %= &= |= ^= <<= >>= expand to `x = x op (rhs)` here
(the sa3 expander only takes += -= *=), so the expander's
immutable check still fires on the plain assignment. If-expression
lowers statement-wise (let mut tmp + if/else assigning tmp, arm
calls hoisted inside their branch) instead of sa3 ternary, which
only works as a whole assignment RHS and cannot hold arm
statements or conditionally-executed arm calls.

batch2 fam3 (enum, no payload):
  enum Color { Red, Green = 5, Blue }   (explicit/auto-inc, top level,
    hoisted before fns in sa3 output; use-before-decl in source is ok)
  Color::Green qualified and bare Green (known variant only);
  enum name as param/return/let/const type annotation (sa3 -> i64);
  comparisons etc. via the ordinary binary operators.
  Payload variants, unknown enum/variant, nested enum, duplicate
  variant names across enums (sa3 bare-variant const table limit)
  are loud named rejects. A let/const/param named like a variant
  shadows it (Rust rule) and is alpha-renamed in sa3 output, since
  sa3 puts bare variants in its global const table.

batch2 fam2 struct (2027-01-02): top-level struct decl with scalar
(i64-class) fields, struct literal (shorthand, any field order;
missing/unknown/duplicate field loud), field read hoisted into any
expression, field write / compound field write lowered (sa3 only
takes whole-RHS read and simple-operand write; compound field write
would pass through sa3 verbatim as invalid SA). let mut vs immutable
field mutation is caught by the sa3 layer (ImmutableAssign), not
here. Nested struct fields (sa3 field read not released:
StructFieldTypeNotReleased), struct param/return (sa3 does not
register the receiver), struct copy (sa3 copy aliases the stack
struct, not Rust move/Copy), tuple/unit/empty struct, struct
update syntax, methods: loud named rejects, see REJECTS.md.

Batch2 fam4 (match, no payload):
  match expr { pat => expr, pat => { stmts [tail] } ... }
  as statement, as expression (let x = match ..; / return / arg /
  tail), nested. Patterns: int / negative int / true / false /
  const name / Enum::Variant (emitted Enum.Variant for the sa3
  expander; resolves once an enum decl exists) / _ / binding
  [mut] x (lowercase; uppercase bare name = const/variant case) /
  or-pattern a | b (arm body duplicated per alternative).
  Catch-all (_ or binding) must be the last arm; a match must be
  exhaustive (catch-all, or true+false) -- no silent miss value.
  sa3 match has no fallthrough and its `break` exits the match,
  not an enclosing loop, so a rt break through a match to a loop
  is lowered with a flag set in the arm + break-out-of-match +
  a flag check after the match that breaks (or propagates
  through outer matches). Break with no enclosing loop rejects.
  Guard / range / payload / destructure / tuple / slice / ref /
  @ patterns are loud named rejects (MatchGuardUnsupported etc).

batch3 (2027-01-02): surface (pub/pub(crate), type alias to
scalar/enum/struct, use of a name defined in this file,
#[allow/inline/cold/must_use], top-level const); char/byte
literals as codepoints, hex/binary/octal and suffixed integer
literals; tuple flatten (let/destructure/copy/t.0 read+write,
param/return loud); fixed array flatten (literal/copy/index
read+write const+variable with div-by-zero OOB trap, .len(),
destructure, for x in arr/[..]); impl methods (associated fn,
&self read-copy, mut self/value self local field copies;
&mut self and &self field write loud); generic scalar fn
monomorphisation (one i64-word instance, turbofish validated
then erased, bounds/const generics loud).

batch4 (2027-01-02): enum payload variants (tuple/struct fields,
flattened tag+payload slots), Option/Result builtins (Some/None/
Ok/Err, match, is_some/is_none/is_ok/is_err/unwrap/unwrap_or),
struct parameters (field-wise flattened params, reconstructed
by-value in the callee) and struct copy, closures (let-bound,
scalar captures copied at definition into a generated fn,
closure-parameter fns specialised per closure). `?` stays loud.

batch5 fam-ret (2027-01-02): aggregate fn return flattening for
struct / payload enum / Option / Result / tuple / array (free
fn, impl method, generic instance, closure-param specialisation
and annotated closure). Mechanism: a hidden trailing out-ptr
parameter; the caller stack_allocs a fresh (n-1)*8 buffer per
call (recursion/nesting safe), the callee stores slots[1:] to
out+0, out+8, ... and returns slot0 in the ordinary SA return
word (1-slot aggregates need no buffer/out param). Aggregate-
return calls are eaten in let / assign / return / tail / arg
(and destructure / match-scrutinee / discard) contexts; in
scalar contexts they materialise a temp aggregate so postfix
field/index/method reads work, and any other scalar use is a
loud named reject. Closure return (a closure as the returned
value) stays loud.

batch5 fam-try (2027-01-02, merged onto the fam-ret mechanism
above): `?` propagation for Option/Result. There is ONE
return ABI -- the fam-ret flattened shape (slot0 = tag in the
return word, payload slot through the hidden trailing out
ptr) -- for struct / payload enum / Option / Result / tuple /
array alike. `o?` / `r?` / `f()?` / `Some(v)?` / `(o)?` inside
a fn (or annotated closure) returning the same Option/Result
yields the payload slot; the wrong tag early-returns None
(payload slot zeroed) / Err(e) (error slot propagated):
store out+0, return the bad tag. `?` in a scalar-return fn
stays TryUnsupported; Option-vs-Result, scalar, or custom
payload-enum operands are TryTypeMismatch; scalar/bare return
in an Option/Result fn (PayloadTypeMismatch /
PayloadReturnUnsupported), return of the other builtin, and
main returning Option/Result are loud.

batch5 fam-string (2027-01-02, merged onto fam-ret): String/
&str/byte-string as a flat fixed-cap value: 33 i64 slots (len
+ 32 byte slots, cap 32 bytes), i.e. one more aggregate kind
("string", kind) in the fam-ret flattening. Literals (incl.
raw/byte, UTF-8 bytes), String::from/new, to_string/to_owned/
clone, let/copy/assign, parameter (33 slots in), return via
the SAME fam-ret ABI as every aggregate (len slot0 in the
return word, byte slots[1:] through the hidden trailing
out-ptr into the caller's stack_alloc buffer; no string-only
out shape), len/is_empty,
==/!=, push (UTF-8 encode), push_str, clear, +=, String + &str,
for b in s.bytes(). Over-cap literal is a loud reject; runtime
push/push_str over cap traps (div-by-zero) before mutating --
never silent truncation. Flat copy semantics: &str is a copy,
no lifetime/borrow write-back; &mut String stays loud.

batch5 fam-vec (2027-01-02): Vec<i64> only, flattened to a fixed
cap of 16 element slots plus a len slot (17 i64 words, base_0=len,
base_1..base_16=elems; no heap). Vec::new / Vec::with_capacity(n)
(n<0 or n>16 traps) / vec![..] / vec![e; n]; let/copy/assign/
param by value (17 scalar slots, callee writes do not write
back); return via the SAME fam-ret agg ABI as every aggregate
(kind ("vec", "i64"), 17 slots: len slot0 in the return word,
elem slots[1:] through the hidden trailing out-ptr into the
caller's stack_alloc buffer; no vec-only out shape; plain free
fn only). push past cap, index at/past len (or negative), and
with_capacity past cap trap div-by-zero, never silently drop or
default. push/pop (Option<i64>)/len/is_empty/clear/contains/
capacity, index read/write/compound-write, for x in v (snapshot
copy). Other element types, Vec fields/payloads/captures, method
chains on a temporary Vec ctor/macro, impl/generic/closure/
main Vec return: loud.

batch6 fam-cont-a (2027-01-03): HashMap<i64, i64> / HashSet<i64>
only, flattened to a fixed cap of 16 entries (49 i64 slots:
base_0=len, per entry occ/key/val triples; a set's val slots stay
0; no heap, no hashing -- linear scan, iteration in slot order,
which is NOT Rust hash order). HashMap::new/with_capacity(n)
(n<0 or n>16 traps)/default; insert (Option old value; updating
an existing key at cap is fine, a 17th distinct key traps
div-by-zero before mutating)/get (Option copy, &k or k)/
contains_key/remove (Option)/len/is_empty/capacity/clear, index
read m[k] (absent key traps, never a silent default; index write
loud), for (k, v) in m / &m / m.iter() (snapshot copy).
HashSet: insert/contains/remove (bool)/len/is_empty/capacity/
clear, for x in s / &s / s.iter() (snapshot). let/copy/assign/
param by value (49 slots, no write-back); return via the SAME
fam-ret agg ABI (kinds ("hashmap", "i64") / ("hashset", "i64"),
len slot0 in the return word, rest through the hidden out-ptr;
plain free fn only). Non-i64 key/value/elem, fields, captures,
get_mut/entry/keys/values, impl/generic/closure/main return:
loud named rejects. get returns an Option<i64> copy, not a
borrow; no Drop/ownership modelling, as everywhere here.

batch5 fam-trait (2027-01-02): trait declarations (required
method signatures, default method bodies), `impl Trait for
Struct`, static dispatch `p.m()` reusing the impl-methods
registry (inherent method wins over a trait method of the same
name; two traits with the same method name make `p.m()`
ambiguous-loud, `Trait::m(p, ...)` resolves it). A default
method not overridden is generated per implementing struct, so
`self.required()` inside a default dispatches to that struct's
implementation; every default body is also checked once against
a synthetic dummy struct (dead check instance) so an overridden
or never-implemented default cannot hide errors, and field
access in a default is loud. Missing required method, extra
method, signature mismatch (self kind / param types / return,
`Self` = implementing struct), duplicate trait/impl/method:
loud named rejects. dyn Trait, generic/supertrait/where/impl
bounds, associated types/consts, generic traits/methods:
loud named rejects (no vtables, no bound monomorphisation).

batch6 fam-corpus (2027-01-03, real-corpus first walls:
RattleDemos 101 files + bob-ref small .rt 11 files; see
REJECTS.md census): Vec<T> for any scalar T (i32/u8/u64/bool/
...; corpus first wall 11/101) -- every scalar type is one i64
word in this prototype (TYPES), so the element type is erased
exactly like a scalar binding or an Option<T> payload slot,
with no width truncation beyond an explicit `as` cast;
aggregate/String/payload elements stay VecElemTypeUnsupported.
Let-patterns (06/07/08/50 shapes): if let / while let /
let-else desugar at token level onto the existing match
machinery (see desugar_let_patterns), scrutinee evaluated
exactly as often as match evaluates it. Let-chains,
if/match/loop/block scrutinees, multi-bind/struct let-else
patterns and non-diverging let-else blocks are loud named
rejects.
batch6 fam-borrow (2027-01-03): safe borrow subset, flattened.
&T scalar param is a value-copy slot (read via *r); &P param is
field-copy slots (r.field / &self methods); &mut T scalar param
and &mut P param / &mut self travel as a real ptr: the caller
stack_allocs a buffer, stores the place, passes the ptr, and
loads + writes back after the call (callee *r / self.field writes
store through the ptr immediately, so every return path, `?`
early return included, keeps them; forwarding a &mut param /
&mut self passes the ptr through and reloads cached field
locals after the nested call). let r = &x / &mut x / &p /
&mut p / &p.field is a direct alias of the place (no copy, *r
sees the place); let s = r copies a shared ref and moves a
&mut ref (moved-from use is loud). Borrows are lexically
registered by root place: a second borrow of a root while a
&mut borrow of it is live (or a &mut borrow while any borrow
is live), direct assignment to a borrowed root, and call-arg
overlap (&x with &mut x, &mut x twice, &mut self receiver with
a borrow of the same root) are BorrowAliasUnsupported; a
value read of a root after a &mut arg in the same call is
likewise loud (method receiver two-phase read excepted).
Escape is loud: reference return (BorrowReturnUnsupported,
&str flat copy excepted as before), borrow in a container /
struct field / payload slot (BorrowContainerUnsupported /
BorrowFieldUnsupported), closure capture, const/static,
nested &&, lifetime annotation (lexical
CharOrLifetimeUnsupported), &mut of an immutable place or a
temporary, deref-write through a shared ref, ref patterns.
&str stays the batch5 flat copy (no borrow registration).
batch6 fam-cont-b (2027-01-03, container B: slice + iterator
chains): `&[i64]` read-only slice, flattened to the same 17
slots as Vec<i64> (len + cap-16 elems, kind ("slice", "i64")).
Param (free/impl/trait/generic fn), let (annotated or inferred
from a slice form), assign/rebind, and argument positions;
sources are &vec / &array / &slice / &[lit] / &vec![..] /
v.as_slice() / a.as_slice() / a slice var copy, plus subslices
&v[lo..hi] / &v[lo..] / &v[..hi] / &v[..] (bounds evaluated
once, out-of-range traps div-by-zero before any copy). Read
surface: len/is_empty/contains, index read (const + variable,
OOB traps), for x in s / &v / v.iter(), and the iterator chains
below. SNAPSHOT semantics, stated plainly: a slice is a flat
COPY taken at the borrow point -- later push/write on the
source Vec/array is NOT seen through the slice, and there is
no write-back (push/pop/clear/capacity/index-write on a slice
are SliceMutateUnsupported/SliceMethodUnsupported, even on a
`let mut` slice binding; mut only allows rebinding). Slice
return, &mut [i64], slice fields/consts/captures/closure
params, non-i64 elements, bare [i64]: loud.
Iterator chains on a Vec/slice/array var (or Vec/array-return
call temp): `.iter()` / `.into_iter()` then any number of
`.map(closure)` / `.filter(closure)` then `.sum()` / `.count()`
as a scalar expression (let/assign/return/tail/arg/cond/...).
SNAPSHOT semantics: len+elems are copied before the loop and
closure captures are copied at chain start, so source mutation
during the chain (only reachable via a called fn's own state,
captures are by-copy) cannot change the iteration; the element
is passed to map/filter closures BY VALUE (write |x| x + 1;
|&x| / |&&x| patterns are accepted sugar for the same copy,
`*x` deref stays loud). into_iter does NOT consume the source
here (it stays usable, like `for x in v`). Terminals other
than sum/count (collect/fold/for_each/next/enumerate/zip/rev/
...), a bare .iter() value, map/filter without a terminal,
and chains on ranges/strings/temporaries: loud
IteratorUnsupported. Nested containers (Vec<Vec<i64>>,
Vec<struct>, Option<Vec<i64>>, Vec<Option<i64>>) are NOT
eaten this batch: loud rejects, registered in REJECTS.md.

batch7 fam-demos (2027-01-03, RattleDemos first walls after
batch6: demos OK 11, Dyn 7 / Method 6 / EnumUnknown(std::) 6 /
Attribute 5 / TraitGeneric 5 / Float 5 / Path 5): ate the
Method wall and the derive part of the Attribute wall; dyn and
std:: fs/env/thread surfaces stay loud (no honest lowering).
Method: Option/Result .map(closure) (closure runs only on
Some/Ok, other tag passes through; captures snapshot at
definition), Option .copied()/.cloned() (scalar payload copy),
String .starts_with(pat) (byte-prefix on flat slots),
Vec .try_reserve(n)/.try_reserve_exact(n) -> Result (within
cap16 Ok(0); past cap or negative Err(1) -- capacity failure
is in this API's contract, nothing silently allocated),
scalar .clone()/.into() identity and .try_into() -> Ok(value)
(one-word scalar caliber, target width not modelled, no
truncation). get_mut (50/103: Option<&mut elem/slice>
write-back) stays MethodUnsupported loud.
Attribute: #[derive(Clone/Copy/PartialEq/Eq/PartialOrd/Ord)]
on a struct only (prescanned, item order free): Clone is a
field-wise copy temp (user impl clone wins), Ord/PartialOrd/
Eq/PartialEq comparisons are lexicographic over declaration-
order i64-class fields (struct literal as comparison operand
in a cond allowed; bare literal cond still loud). Other
derive traits (Debug/Serialize/...), derive on fn/enum/field,
cfg/macro_use/unconfined: AttributeUnsupported loud. Cmp
without the derive is DeriveCmpUnsupported. Demos OK
11 -> 17 (01/31/37/38/44/84, all true-SA check/run 42);
bob-small first walls unchanged (float/$ macro ahead).
batch7 fam-nested (2027-01-03): nested containers, flat
fixed-cap. Vec<Vec<scalar>> outer cap 8 x inner cap 8 = 73
slots (deliberately smaller than 16x16=273; registered),
Vec<Option<scalar>> cap 16 = 33 slots, Option<Vec<scalar>>
= 18 slots (tag + full cap-16 inner Vec). Vec::new/
with_capacity (over nested cap traps), vec![vec![..]] /
vec![Some(..), None] / vec![elem; n], Some(vec![..]) / None,
let/copy/assign/param by value/return via the fam-ret agg
ABI (plain free fn return only, like Vec), push/pop/clear/
len/is_empty/capacity, index read/write, v[i][j] read/write,
v[i].push/pop/clear with write-back, for inner in v / &v /
v.iter() (snapshot), for o in w, o.is_some/is_none/unwrap/
unwrap_or, vecvec pop -> Option<Vec<..>>, match v[i] on
vecopt. SNAPSHOT semantics, stated plainly: an index read
v[i] materialises a flat COPY of the inner Vec/Option (let
inner = v[i] then mutating inner does not write back; the
statement forms v[i] = .., v[i][j] op= .., v[i].push(..)
DO write back); for iteration snapshots the whole container
and each element binding is a copy; copy/param/return are
flat slot copies, no aliasing, no Drop/ownership modelling.
Over-cap push/inner-push/long-inner push, OOB index and
unwrap-None trap div-by-zero BEFORE mutating, never a silent
drop/truncation; over-cap macro literals are loud
NestedCapExceeded. Residual loud rejects: deeper nesting
(Vec<Vec<Vec<..>>>), Vec<Result<..>>/Result<Vec<..>>/
Option<Option<..>>, match/if-let on a nested container
incl. Option<Vec<..>> Some(v) binding
(NestedMatchUnsupported), Vec<Option<..>>.pop() value
(Option<Option<..>>, NestedPopUnsupported; statement pop
discard works), `?` on Option<Vec<..>>, iterator chains,
fields/consts/captures/closure params+returns/trait
signatures/impl+generic+main returns, turbofish nested ctor.
batch7 fam-floatmacro (2027-01-03): float + macros. SA has true
float instructions (fadd/fsub/fmul/fdiv/fneg/fcmp_*/sitofp/
fptosi, verified on sa-baseline-ffd5d860); the sa3 expander
rejects float literals (FloatOutOfScope), so float ops go
through its @sa: verbatim block. f64 literals/annotations/
arithmetic/comparison/casts, f32 where compile-time rounding
is exact (literals, bindings, params, returns, comparisons,
f32->f64 cast); f32 arithmetic and f64->f32 cast reject
(Float32ArithUnsupported/CastFloat32Unsupported, SA float is
f64-width and does not round). macro_rules! simple forms
($x:expr/ident/literal/ty/tt, multi-arm, $(...)* repetition)
expand at token level with $x:expr parenthesised and body
bindings alpha-renamed; assert!/debug_assert!/assert_eq!/
assert_ne! check once and trap on failure, panic!/todo!/
unimplemented! trap (div-by-zero idiom), matches! desugars to
match, never return -> !, block expressions { stmts; tail }.

batch8 fam-dyn (2027-01-03): dyn wall. &dyn Fn(..) -> T /
impl Fn(..) / Box<dyn Fn(..)> params and &dyn Trait /
impl Trait params are specialised per concrete closure /
struct at each call site (the closure-param specialisation
generalised to spec params; NO vtable is emitted, dispatch
is static per concrete type, multiple spec params and
inherent-method spec params included; uncalled spec fns are
dummy-specialised once so their bodies are still checked).
Concrete struct fields / closure captures travel as trailing
extra params: snapshot semantics (fields copied at the call,
&self trait methods read call-point values; &mut dyn Trait
rejects DynMutUnsupported because writes would not write
back). let q: &dyn Fn(..) = &closure, let f: Box<dyn Fn(..)>
= Box::new(closure), let d: &dyn Trait = &place and closure
alias bindings are eaten; dyn bindings only dispatch trait
methods (inherent same-name never wins) or forward as dyn/
impl arguments -- field access, non-trait methods and value
escape are loud. Vec/slice closure capture is a 17-slot flat
snapshot (later source mutation is not seen, same caliber as
scalar capture). Vec<dyn Fn(..) -> scalar> / Vec<Box<dyn
Fn(..)>> local bindings: flat fixed-cap 8, each element a
tag + up to 4 capture slots, v[i](args) dispatches by tag
if-chain; over-cap push and OOB index trap (div-by-zero)
before any mutation/call; push of a NEW closure after a
call site rejects DynVecPushAfterCallUnsupported (the
dispatch table is fixed at parse time). Bare dyn, dyn +
bound, dyn/impl/Box return escape (demos 62/101), trait
method dyn params, generic dyn params and Vec<dyn Fn>
param/return/copy/iteration (demo 64 for-iter) stay loud;
see REJECTS.md batch8 section.
batch8 fam-std (2027-01-03): demos std pure-compute surface.
std::mem::replace/swap/take on a scalar &mut place (var / struct
field / self.field / &mut ref forward; old value captured before
the replacement expression runs), size_of/align_of::<scalar>
(width table; aggregate layout loud). HashMap/HashSet unannotated
ctor already inferred i64 (batch6); BTreeMap<i64, i64> reuses the
cap16 cont layout and BTreeMap<String, i64> is a true flat store
at cap4 (len + 4x(occ + String cap32 key + val) = 141 slots;
unannotated BTreeMap::new() defaults to the String-key kind --
annotate or turbofish for i64 keys, a wrong-key insert is loud).
VecDeque<scalar> cap16 (len + elems in order, push/pop at both
ends by shifting), Duration as one i64 nanosecond slot (ctor
bounds trap, never wrap; MAX is the i64-nanos cap), &Path/PathBuf
as the String cap32 slot shape (Path::new truly stores the bytes;
push/join/is_absolute/is_relative/eq, fs surface loud), Ordering
as a builtin enum Less=-1/Equal=0/Greater=1 (std::cmp path, match
patterns, scalar .cmp()). All new flat kinds travel the cont
machinery: let/copy/assign/param by value, plain-free-fn return
via fam-ret, clone; impl/generic/closure/main return, fields,
captures and const stay loud like HashMap. Iteration: VecDeque
for/iter snapshot; BTreeMap<String, _> for is loud (String key
binding not modelled).
batch8 fam-fs (2027-01-03): std::io surface that is honest
without real file IO, plus loud fs rejects. VERIFIED on
oc_main.exe (local OCaml sa): the SA `run` interpreter has NO
real file IO -- @extern open/read/write/close/fopen/fread/
fwrite/fclose/access/unlink/stat and @sys_open all check OK
but run fails "unknown extern ... (not implemented by the
ocaml-sci interpreter)"; the only file-ish externs it does
implement, fd_open/fd_read/fd_close, are constant stubs
(fd_open always 3 even for a missing/garbage path, fd_read
always 3 regardless of fd/content, fd_close always 0), so
lowering std::fs onto them (or onto an in-memory map) would
be a virtual filesystem impersonating the real one and is
refused: every std::fs:: path in expression or type position
is FsUnsupported. sa_print_bytes (stdout) is real but is not
file IO. What IS eaten: std::io::Result<T> / io::Result<T>
(scalar or unit T) as a third payload builtin "IoResult"
(tag + Ok value / Err kind-code, same 2-slot layout as
Result but a distinct type: no implicit conversion either
way), std::io::Error as a kind-code word (Error::from(kind),
Error::new(kind, msg) with msg evaluated but not stored --
kind-only model, Display/Debug formatting stays loud),
std::io::ErrorKind::<Kind> codes, e.kind() on a tracked
io::Error binding (match Err(e) on an io::Result, io::Error
param/let, map_err closure param), and Result/Option
.and_then(closure) / Result.map_err(closure) (closure runs
only on the matching tag; and_then closure return kind is
inferred from the receiver when unannotated, map_err on an
io::Result yields a plain Result). `?`, unwrap, is_ok/is_err,
map, match Ok/Err all work on io::Result through the payload
machinery. std::io::stdin/stdout/stderr and other io paths
are IoUnsupported; unknown ErrorKind names are
IoErrorKindUnknown; aggregate T in io::Result<T> (Vec<u8>,
String: the fs::read shapes) is IoResultPayloadUnsupported.

Everything else is a LOUD named reject (Rt2Sa3Error, with line),
never silently dropped or approximated. See REJECTS.md registry:
ownership/Drop, exceptions, cap, defcache are NOT eaten by
sa3; this transpiler either lowers them in later batches or
rejects them loudly here.
"""
import re, sys

class Rt2Sa3Error(Exception):
    def __init__(self, name, line, msg=""):
        super().__init__(f"{name} line {line}: {msg}")
        self.name, self.line = name, line

TYPES = {"i32": "i32", "i64": "i64", "u32": "i64", "u64": "i64",
         "usize": "i64", "isize": "i64", "bool": "i64",
         "u8": "i64", "u16": "i64", "i8": "i64", "i16": "i64",
         "char": "i64"}
# fam8 cast targets. Values are all carried in i64 words (TYPES).
CAST_IDENTITY = {"i64", "usize", "u64", "isize", "char"}
CAST_MASK = {"u8": 255, "u16": 65535, "u32": 4294967295}
CAST_SIGN = {"i8": (255, 128), "i16": (65535, 32768),
             "i32": (4294967295, 2147483648)}
CAST_FLOAT = {"f16", "f32", "f64", "f128"}
# compound ops the sa3 expander does not take: expand to x = x op (rhs)
COMPOUND_EXPAND = {"/=": "/", "%=": "%", "&=": "&", "|=": "|",
                   "^=": "^", "<<=": "<<", ">>=": ">>"}
COMPOUND_ALL = ("+=", "-=", "*=") + tuple(COMPOUND_EXPAND)
REJECT_KW = {
    "impl": "ImplUnsupported", "trait": "TraitUnsupported",
    "unsafe": "UnsafeUnsupported",
    "pub": "PubUnsupported", "use": "UseUnsupported",
    "mod": "ModUnsupported", "async": "AsyncUnsupported",
    "move": "MoveUnsupported", "ref": "RefUnsupported",
    "dyn": "DynUnsupported", "where": "WhereUnsupported",
    "type": "TypeAliasUnsupported", "static": "StaticUnsupported",
}
BINOPS = ["<<", ">>", "<=", ">=", "==", "!=", "+", "-", "*", "/",
          "%", "&", "^", "|", "<", ">"]
# names that may not be enum/variant/binding names in this subset
KEYWORDS = set(REJECT_KW) | set(TYPES) | {
    "fn", "let", "mut", "const", "if", "else", "while", "return",
    "break", "continue", "true", "false", "enum", "struct",
    "self", "Self"}
I64_MIN, I64_MAX = -(2 ** 63), 2 ** 63 - 1
# batch5 fam-string: flat fixed-cap string, len + byte slots
STR_CAP = 32
STR_SLOTS = STR_CAP + 1
# batch5 fam-vec: Vec<i64> fixed-cap flatten, len + elems
VEC_CAP = 16
VEC_SLOTS = VEC_CAP + 1
# batch6 fam-borrow: reference kinds from ty() / param sigs.
# ("ref", sa3ty) &T scalar, ("refmut", sa3ty) &mut T scalar,
# ("refstruct", name) &P, ("refmutstruct", name) &mut P.
REF_KINDS = ("ref", "refmut", "refstruct", "refmutstruct")
# batch6 fam-cont-a: HashMap<i64, i64> / HashSet<i64> fixed-cap
# flatten, len + 16 occ/key/val triples (set val slots unused)
CONT_CAP = 16
CONT_SLOTS = 1 + 3 * CONT_CAP
CONT_PREFIX = {"hashmap": "HashMap", "hashset": "HashSet",
               "btreemap": "BTreeMap", "btreestr": "BTreeMap",
               "vecdeque": "VecDeque", "duration": "Duration",
               "path": "Path", "pathbuf": "PathBuf"}
# batch8 fam-std flat kinds riding the cont machinery:
# BTreeMap<String, i64> cap4 true store (String cap32 keys are
# wide: 1 + 4*(1 occ + 33 key + 1 val) = 141 slots, deliberately
# small like the nested-container caps; a 5th distinct key traps
# before mutating, updating an existing key at cap succeeds).
# VecDeque<scalar> cap16 in-order slots; Duration one i64
# nanosecond slot; &Path/PathBuf the String cap32 slot shape.
BTSTR_CAP = 4
BTSTR_ENTRY = 1 + STR_SLOTS + 1
BTSTR_SLOTS = 1 + BTSTR_CAP * BTSTR_ENTRY
STD_SLOTS = {"hashmap": CONT_SLOTS, "hashset": CONT_SLOTS,
             "btreemap": CONT_SLOTS, "btreestr": BTSTR_SLOTS,
             "vecdeque": VEC_SLOTS, "duration": 1,
             "path": STR_SLOTS, "pathbuf": STR_SLOTS}
ORDERING_VALS = {"Less": -1, "Equal": 0, "Greater": 1}
SIZE_OF = {"i8": 1, "u8": 1, "bool": 1, "i16": 2, "u16": 2,
           "i32": 4, "u32": 4, "f32": 4, "char": 4,
           "i64": 8, "u64": 8, "usize": 8, "isize": 8,
           "f64": 8, "Ordering": 1}
# batch8 fam-fs: std::io::ErrorKind codes (internal flat-model
# codes, not Rust discriminants -- those are unstable; only
# equality between kind() and ErrorKind::<Kind> is modelled).
IO_ERROR_KINDS = {
    "NotFound": 1, "PermissionDenied": 2, "ConnectionRefused": 3,
    "ConnectionReset": 4, "ConnectionAborted": 5,
    "NotConnected": 6, "AddrInUse": 7, "AddrNotAvailable": 8,
    "BrokenPipe": 9, "AlreadyExists": 10, "WouldBlock": 11,
    "InvalidInput": 12, "InvalidData": 13, "TimedOut": 14,
    "WriteZero": 15, "Interrupted": 16, "Other": 17,
    "UnexpectedEof": 18, "OutOfMemory": 19,
    "FilesystemQuotaExceeded": 20, "FileTooLarge": 21,
    "ResourceBusy": 22, "ExecutableFileBusy": 23,
    "Deadlock": 24, "CrossesDevices": 25, "TooManyLinks": 26,
    "InvalidFilename": 27, "ArgumentListTooLong": 28,
    "FilesystemLoop": 29, "StaleNetworkFileHandle": 30,
    "StorageFull": 31, "NotSeekable": 32, "QuotaExceeded": 33,
}
# batch7 fam-nested: nested containers, flat fixed-cap.
# Vec<Vec<scalar>>: outer cap 8 x inner cap 8 (NOT 16x16=273
# slots: the nested cap is deliberately smaller, registered in
# README/REJECTS; over-cap traps before mutating).
#   slots 1 + 8*(1+8) = 73; base_0 outer len, inner i len at
#   base_{1+9i}, elems base_{2+9i}..base_{9+9i}.
# Vec<Option<scalar>>: cap 16, slots 1+16*2=33; elem i tag
#   base_{1+2i}, val base_{2+2i}.
# Option<Vec<scalar>>: slots 1+17=18; base_0 tag, inner Vec
#   len+cap16 elems at base_1..base_17.
# Index reads materialise a snapshot copy temp (inner Vec /
# Option); index writes and v[i].push/pop/clear go through
# statement intercepts and write back. Copy/param/return are
# the fam-ret flat slots (plain free fn return, like Vec).
NEST_OUTER_CAP = 8
NEST_INNER_CAP = 8
VECVEC_SLOTS = 1 + NEST_OUTER_CAP * (1 + NEST_INNER_CAP)
VECOPT_CAP = 16
VECOPT_SLOTS = 1 + 2 * VECOPT_CAP
OPTVEC_SLOTS = 1 + VEC_SLOTS
NESTED_KINDS = ("vecvec", "vecopt", "optvec")
NESTED_SLOTS = {"vecvec": VECVEC_SLOTS, "vecopt": VECOPT_SLOTS,
                "optvec": OPTVEC_SLOTS}
NESTED_NAME = {"vecvec": "Vec<Vec<scalar>>",
               "vecopt": "Vec<Option<scalar>>",
               "optvec": "Option<Vec<scalar>>"}
# batch8 fam-dyn: Vec<dyn Fn(..) -> scalar> flat fixed-cap.
# Cap 8 elements x (tag + 4 capture slots) + len = 41 slots;
# tag identifies the concrete closure (dispatch is an if
# chain over closures pushed before the call site), capture
# slots are the closure's snapshot captures. Over-cap push /
# OOB index trap div-by-zero before mutating, never drop.
DYNVEC_CAP = 8
DYNVEC_CAPCAP = 4
DYNVEC_ELEM_SLOTS = 1 + DYNVEC_CAPCAP
DYNVEC_SLOTS = 1 + DYNVEC_CAP * DYNVEC_ELEM_SLOTS

def lex(src):
    toks, i, line = [], 0, 1
    while i < len(src):
        c = src[i]
        if c == "\n":
            line += 1; i += 1; continue
        if c.isspace():
            i += 1; continue
        if src.startswith("//", i):
            while i < len(src) and src[i] != "\n": i += 1
            continue
        if src.startswith("/*", i):
            j = src.find("*/", i)
            if j < 0: raise Rt2Sa3Error("UnterminatedComment", line)
            line += src.count("\n", i, j); i = j + 2; continue
        if c == '"' or (c == "b" and (src[i+1:i+2] == '"' or
                (src[i+1:i+2] == "r" and src[i+2:i+3] in ('"', "#")))) or \
                (c == "r" and src[i+1:i+2] in ('"', "#")):
            # batch5: "..." / b"..." / r"..." / r#"..."# / br#"..."#
            # -> STR/BSTR token carrying exact bytes (UTF-8 for str).
            # Cap is checked where the value materialises.
            is_byte = c == "b"
            is_raw = c == "r" or src[i+1:i+2] == "r"
            j = i + (2 if is_byte and is_raw else 1 if c in "rb" else 0)
            if is_raw:
                hashes = 0
                while src[j:j+1] == "#":
                    hashes += 1; j += 1
                if src[j:j+1] != '"':
                    raise Rt2Sa3Error("BadStringLiteral", line, "raw")
                end = src.find('"' + "#" * hashes, j + 1)
                if end < 0:
                    raise Rt2Sa3Error("UnterminatedString", line)
                text = src[j+1:end]
                if is_byte and any(ord(ch) > 127 for ch in text):
                    raise Rt2Sa3Error("ByteStringNonAscii", line)
                toks.append(("BSTR" if is_byte else "STR",
                             text.encode("utf-8"), line))
                line += text.count("\n")
                i = end + 1 + hashes; continue
            j += 1  # opening quote
            out = bytearray()
            while True:
                if j >= len(src) or src[j] == "\n":
                    raise Rt2Sa3Error("UnterminatedString", line)
                ch = src[j]
                if ch == '"':
                    j += 1; break
                if ch == "\\":
                    esc = src[j+1:j+2]
                    simple = {"n": 10, "t": 9, "r": 13, "0": 0,
                              "\\": 92, '"': 34, "'": 39}
                    if esc in simple:
                        out.append(simple[esc]); j += 2; continue
                    if esc == "\n":  # continuation: skip ws
                        line += 1; j += 2
                        while j < len(src) and src[j] in " \t\r\n":
                            if src[j] == "\n": line += 1
                            j += 1
                        continue
                    if esc == "x":
                        m = re.match(r"[0-9A-Fa-f]{2}", src[j+2:])
                        if not m:
                            raise Rt2Sa3Error("BadStringLiteral",
                                              line, "\\x")
                        val = int(m.group(0), 16)
                        if not is_byte and val > 127:
                            raise Rt2Sa3Error(
                                "BadStringLiteral", line,
                                "\\x in str is ASCII only")
                        out.append(val); j += 4; continue
                    if esc == "u" and src[j+2:j+3] == "{" and                             not is_byte:
                        m = re.match(r"([0-9A-Fa-f_]+)\}", src[j+3:])
                        if not m:
                            raise Rt2Sa3Error("BadStringLiteral",
                                              line, "\\u")
                        cp = int(m.group(1).replace("_", ""), 16)
                        if cp > 0x10FFFF or 0xD800 <= cp <= 0xDFFF:
                            raise Rt2Sa3Error("BadStringLiteral",
                                              line, "\\u range")
                        out += chr(cp).encode("utf-8")
                        j += 3 + m.end(); continue
                    raise Rt2Sa3Error("BadStringLiteral", line, esc)
                if is_byte and ord(ch) > 127:
                    raise Rt2Sa3Error("ByteStringNonAscii", line)
                out += ch.encode("utf-8"); j += 1
            toks.append(("BSTR" if is_byte else "STR",
                         bytes(out), line))
            i = j; continue
        if c == "'" or (c == "b" and src[i+1:i+2] == "'"):
            # char 'a' / byte b'a' literal -> codepoint INT (batch3).
            # A lifetime ('a in a type) does not match the closing
            # quote shape and stays a loud reject.
            is_byte = c == "b"
            j = i + (2 if is_byte else 1)
            if j >= len(src):
                raise Rt2Sa3Error("CharOrLifetimeUnsupported", line)
            if src[j] == "\\":
                esc = src[j+1:j+2]
                simple = {"n": 10, "t": 9, "r": 13, "0": 0,
                          "\\": 92, "'": 39, '"': 34}
                if esc in simple:
                    val, j = simple[esc], j + 2
                elif esc == "x":
                    m = re.match(r"[0-9A-Fa-f]{1,2}", src[j+2:])
                    if not m:
                        raise Rt2Sa3Error("BadCharLiteral", line)
                    val, j = int(m.group(0), 16), j + 2 + m.end()
                elif esc == "u" and src[j+2:j+3] == "{":
                    m = re.match(r"([0-9A-Fa-f_]+)\}", src[j+3:])
                    if not m or is_byte:
                        raise Rt2Sa3Error("BadCharLiteral", line)
                    val = int(m.group(1).replace("_", ""), 16)
                    j = j + 3 + m.end()
                else:
                    raise Rt2Sa3Error("BadCharLiteral", line, esc)
            elif src[j] == "'":
                raise Rt2Sa3Error("CharOrLifetimeUnsupported", line)
            else:
                val, j = ord(src[j]), j + 1
            if src[j:j+1] != "'":
                raise Rt2Sa3Error("CharOrLifetimeUnsupported", line)
            if is_byte and val > 127:
                raise Rt2Sa3Error("ByteLiteralNonAscii", line, str(val))
            toks.append(("INT", str(val), line))
            i = j + 1; continue
        # batch7 float literals: 1.5 / 1.5f32 / 1e3 / 1.5e-3f64 /
        # 1. / 1f64. .5 is not rt syntax: named reject, never a
        # field-access misread. 1..2 stays a range (dot guard).
        if c == "." and src[i+1:i+2].isdigit() and \
                not (toks and toks[-1][0] in
                     ("ID", "INT", "FLOAT", ")", "]")):
            m = re.match(r"\.\d[\d_]*", src[i:])
            raise Rt2Sa3Error("FloatLiteralUnsupported", line,
                              m.group(0) + " (write 0" +
                              m.group(0) + ")")
        m = re.match(
            r"\d[\d_]*\.\d[\d_]*(?:[eE][+-]?[\d_]+)?"
            r"(?:f16|f32|f64|f128)?"
            r"|\d[\d_]*[eE][+-]?[\d_]+(?:f16|f32|f64|f128)?"
            r"|\d[\d_]*\.(?![\d._A-Za-z])"
            r"|\d[\d_]*(?:f16|f32|f64|f128)(?![0-9A-Za-z_])",
            src[i:])
        if m:
            i += m.end()
            if src[i:i+1] in ("e", "E"):
                raise Rt2Sa3Error("FloatLiteralUnsupported", line,
                                  m.group(0) + src[i:i+2])
            toks.append(("FLOAT", m.group(0).replace("_", ""),
                         line))
            continue
        m = re.match(r"\d[\d_]*[eE][+-]?(?!\d)", src[i:])
        if m:
            raise Rt2Sa3Error("FloatLiteralUnsupported", line,
                              m.group(0))
        m = re.match(r"0[xX]([0-9A-Fa-f_]+)|0[bB]([01_]+)|0[oO]([0-7_]+)",
                     src[i:])
        if m:
            digits = next(g for g in m.groups() if g is not None)
            base = 16 if m.group(1) else 2 if m.group(2) else 8
            val = int(digits.replace("_", ""), base)
            i += m.end()
            suf = re.match(r"(i8|i16|i32|i64|isize|u8|u16|u32|u64|usize)",
                           src[i:])
            if suf: i += suf.end()
            toks.append(("INT", str(val), line)); continue
        m = re.match(r"\d[\d_]*", src[i:])
        if m:
            i += m.end()
            suf = re.match(r"(i8|i16|i32|i64|isize|u8|u16|u32|u64|usize)",
                           src[i:])
            if suf: i += suf.end()
            toks.append(("INT", m.group(0).replace("_", ""), line))
            continue
        m = re.match(r"[A-Za-z_][A-Za-z0-9_]*", src[i:])
        if m:
            toks.append(("ID", m.group(0), line)); i += m.end(); continue
        three = src[i:i+3]
        if three in ("<<=", ">>=", "..="):
            toks.append((three, three, line)); i += 3; continue
        two = src[i:i+2]
        if two in ("->", "=>", "+=", "-=", "*=", "/=", "%=", "&=",
                   "|=", "^=", "&&", "||", "<<", ">>", "<=", ">=",
                   "==", "!=", "::", ".."):
            toks.append((two, two, line)); i += 2; continue
        if c in "(){}[];,.:=<>+-*/%&^|!?@#$":
            toks.append((c, c, line)); i += 1; continue
        raise Rt2Sa3Error("BadChar", line, repr(c))
    toks.append(("EOF", "", line))
    return toks

# ---------- batch6 fam-corpus: let-patterns (real corpus shapes
# RattleDemos 06 if let Some(v)=o / 07 let Some(v)=o else
# {return 0} / 08 while let Some(x)=v.pop() / 50+103 if let
# statement form). Token-level desugar onto the existing match
# machinery (payload binds, break flag, arm tail values all
# already true-SA verified), so no new lowering semantics:
#   if let P = e { A } else { B }  -> match e { P => { A } _ => { B } }
#   if let P = e { A }             -> match e { P => { A } _ => {} }
#   else if ...                    -> _ => if ... (arm expr)
#   while let P = e { A }          -> loop { match e { P => { A }
#                                                      _ => break } }
#   let Some(v) = e else { return .. };
#       -> let v = match e { Some(v) => v, _ => { return .. } };
#   let <no-bind P> = e else { .. }; -> match e { P => {} _ => {..} };
# Scrutinee is evaluated exactly as often as match evaluates it
# (once per if-let / let-else, once per while-let iteration).
# Let-chains (&& / || after the scrutinee), if/match/loop/block
# scrutinees, multi-bind / struct let-else patterns and a
# non-diverging let-else block are loud named rejects, never
# guessed. A refutable `let P = e;` with no else is likewise
# named (LetPatternUnsupported), not a bare parse Expected.
_LET_PAT_OPEN = {"(": ")", "[": "]", "{": "}"}

def _lp_match(toks, i):
    """Index of the bracket closing toks[i], or None."""
    stack = [_LET_PAT_OPEN[toks[i][0]]]
    j = i + 1
    while j < len(toks):
        k = toks[j][0]
        if k in _LET_PAT_OPEN:
            stack.append(_LET_PAT_OPEN[k])
        elif k in (")", "]", "}"):
            if k != stack[-1]:
                return None
            stack.pop()
            if not stack:
                return j
        elif k == "EOF":
            return None
        j += 1
    return None

def _lp_scan(toks, i, targets):
    """First index >= i at bracket depth 0 whose kind is in
    targets, jumping matched bracket groups; None at ; / EOF /
    an unmatched closer. A `{` group is jumped only when `{`
    itself is not a target (pattern struct braces vs the
    then-block brace)."""
    j = i
    while j < len(toks):
        k = toks[j][0]
        if k in targets:
            return j
        if k in (";", "EOF", ")", "]", "}"):
            return None
        if k in _LET_PAT_OPEN:
            end = _lp_match(toks, j)
            if end is None:
                return None
            j = end + 1
            continue
        j += 1
    return None

def _lp_scrutinee(toks, i, line):
    """Scrutinee tokens from i up to the then/else brace.
    Returns (scrut_toks, brace_index)."""
    if toks[i][0] == "{" or (toks[i][0] == "ID" and
            toks[i][1] in ("if", "match", "loop", "while", "for")):
        raise Rt2Sa3Error("LetPatternScrutineeUnsupported", line,
                          toks[i][1] + " scrutinee")
    brace = _lp_scan(toks, i, ("{",))
    if brace is None:
        raise Rt2Sa3Error("LetPatternUnsupported", line,
                          "no block after scrutinee")
    scrut = toks[i:brace]
    # let-chain: top-level && / || inside the scrutinee span
    j = 0
    while j < len(scrut):
        if scrut[j][0] in ("&&", "||"):
            raise Rt2Sa3Error("LetChainUnsupported", scrut[j][2],
                              scrut[j][0])
        if scrut[j][0] in _LET_PAT_OPEN:
            end = _lp_match(scrut, j)
            j = (end + 1) if end is not None else j + 1
            continue
        j += 1
    return scrut, brace

def _lp_if_extent(toks, i):
    """End index (exclusive) of the if / if-let statement or
    expression starting at toks[i] == if; None if malformed
    (the parser then reports it in its own vocabulary)."""
    j = i + 1
    if toks[j][0] == "ID" and toks[j][1] == "let":
        eq = _lp_scan(toks, j + 1, ("=",))
        if eq is None:
            return None
        brace = _lp_scan(toks, eq + 1, ("{",))
    else:
        brace = _lp_scan(toks, j, ("{",))
    if brace is None:
        return None
    end = _lp_match(toks, brace)
    if end is None:
        return None
    end += 1
    if toks[end][0] == "ID" and toks[end][1] == "else":
        if toks[end + 1][0] == "ID" and toks[end + 1][1] == "if":
            return _lp_if_extent(toks, end + 1)
        if toks[end + 1][0] == "{":
            close = _lp_match(toks, end + 1)
            return None if close is None else close + 1
        return None
    return end

def _lp_block(toks, brace, line):
    end = _lp_match(toks, brace)
    if end is None:
        raise Rt2Sa3Error("LetPatternUnsupported", line,
                          "unterminated block")
    return toks[brace:end + 1], end + 1

def _lp_rewrite_if_while(toks, i):
    """if let / while let at i -> replacement token list, or
    None when malformed (parser reports it)."""
    kw, line = toks[i][1], toks[i][2]
    eq = _lp_scan(toks, i + 2, ("=",))
    if eq is None:
        return None
    pat = toks[i + 2:eq]
    scrut, brace = _lp_scrutinee(toks, eq + 1, line)
    body, end = _lp_block(toks, brace, line)
    def T(kind, val=None):
        return (kind, val if val is not None else kind, line)
    match = [T("ID", "match")] + scrut + [T("{"), ] + pat + \
        [T("=>")] + body
    if kw == "while":
        return ([T("ID", "loop"), T("{")] + match +
                [T("ID", "_"), T("=>"), T("ID", "break"),
                 T("}"), T("}")], end)
    if toks[end][0] == "ID" and toks[end][1] == "else":
        if toks[end + 1][0] == "ID" and toks[end + 1][1] == "if":
            eend = _lp_if_extent(toks, end + 1)
            if eend is None:
                return None
            return (match + [T("ID", "_"), T("=>")] +
                    toks[end + 1:eend] + [T("}")], eend)
        if toks[end + 1][0] == "{":
            ebody, eend = _lp_block(toks, end + 1, line)
            return (match + [T("ID", "_"), T("=>")] + ebody +
                    [T("}")], eend)
        return None
    return (match + [T("ID", "_"), T("=>"), T("{"), T("}"),
                     T("}")], end)

def _lp_rewrite_let_else(toks, i):
    """Refutable `let P = e else { .. };` at i. Returns
    (replacement, end) or None when this is not a refutable
    let at all (plain binding / destructure: parser's own
    surface). Raises named rejects for refutable shapes this
    batch does not eat."""
    line = toks[i][2]
    t1 = toks[i + 1]
    refutable = (
        t1[0] in ("INT", "-") or
        (t1[0] == "ID" and t1[1] in ("true", "false")) or
        (t1[0] == "ID" and toks[i + 2][0] in ("(", "{", "::")))
    if not refutable:
        # plain / unit-variant binding: only a let-else when a
        # top-level `else` follows the scrutinee (a plain let
        # with an if-expression scrutinee is the parser's)
        if t1[0] == "ID" and toks[i + 2][0] == "=" and \
                toks[i + 3][1] not in ("if", "match", "loop") and \
                toks[i + 3][0] not in ("{", "|", "||"):
            j = i + 3
            while j < len(toks):
                k = toks[j][0]
                if k == "ID" and toks[j][1] == "else":
                    if t1[1] != "None":
                        raise Rt2Sa3Error(
                            "LetElsePatternUnsupported", line,
                            t1[1] + ": plain binding let-else")
                    refutable = True
                    break
                if k in (";", "EOF", ")", "]", "}"):
                    break
                if k in _LET_PAT_OPEN:
                    end = _lp_match(toks, j)
                    if end is None:
                        break
                    j = end + 1
                    continue
                j += 1
        if not refutable:
            return None
    eq = _lp_scan(toks, i + 1, ("=",))
    if eq is None:
        return None
    pat = toks[i + 1:eq]
    for t in pat:
        if t[0] == "ID" and t[1] == "ref":
            raise Rt2Sa3Error("RefUnsupported", t[2], "ref")
        if t[0] in ("&", "&&"):
            raise Rt2Sa3Error("BorrowUnsupported", t[2], t[0])
    # scrutinee up to a top-level `else` (or the closing ;)
    if toks[eq + 1][0] == "{" or (toks[eq + 1][0] == "ID" and
            toks[eq + 1][1] in ("if", "match", "loop")):
        raise Rt2Sa3Error("LetPatternScrutineeUnsupported", line,
                          toks[eq + 1][1] + " scrutinee")
    j, else_at = eq + 1, None
    while j < len(toks):
        k = toks[j][0]
        if k == "ID" and toks[j][1] == "else":
            else_at = j
            break
        if k in (";", "EOF", ")", "]", "}"):
            break
        if k in _LET_PAT_OPEN:
            end = _lp_match(toks, j)
            if end is None:
                break
            j = end + 1
            continue
        j += 1
    if else_at is None:
        raise Rt2Sa3Error("LetPatternUnsupported", line,
                          "refutable let pattern needs else")
    scrut = toks[eq + 1:else_at]
    if toks[else_at + 1][0] != "{":
        raise Rt2Sa3Error("LetElseUnsupported", line,
                          "else must be a block")
    ebody, end = _lp_block(toks, else_at + 1, line)
    if toks[end][0] == ";":
        end += 1
    inner = ebody[1:-1]
    if inner and inner[-1][0] != ";":
        # corpus shape `else {return 0}`: the arm-block parser
        # wants the statement semicolon the source omits
        ebody = ebody[:-1] + [(";", ";", line)] + ebody[-1:]
        inner = ebody[1:-1]
    if not inner or inner[0][0] != "ID" or \
            inner[0][1] not in ("return", "break", "continue"):
        raise Rt2Sa3Error(
            "LetElseDivergingUnsupported", line,
            "else block must start with return/break/continue")
    def T(kind, val=None):
        return (kind, val if val is not None else kind, line)
    # single payload binding: Some(v) / Ok(mut v) / E::A(v)
    bind = None
    vals = [t[1] for t in pat]
    kinds = [t[0] for t in pat]
    if kinds[-1] == ")" and "(" in kinds:
        open_at = kinds.index("(")
        head, args = pat[:open_at], pat[open_at + 1:-1]
        if head and all(t[0] == "ID" or t[0] == "::"
                        for t in head):
            if len(args) == 1 and args[0][0] == "ID" and \
                    args[0][1] != "_":
                bind = (args[0][1], False)
            elif len(args) == 2 and args[0][1] == "mut" and \
                    args[1][0] == "ID":
                bind = (args[1][1], True)
            elif all(t[1] == "_" or t[0] == "," for t in args):
                bind = None  # no-bind payload pattern
            else:
                raise Rt2Sa3Error(
                    "LetElsePatternUnsupported", line,
                    " ".join(vals))
    elif "{" in kinds or len(pat) > 3:
        raise Rt2Sa3Error("LetElsePatternUnsupported", line,
                          " ".join(vals))
    if bind is not None:
        name, mut = bind
        return ([T("ID", "let")] +
                ([T("ID", "mut")] if mut else []) +
                [T("ID", name), T("="), T("ID", "match")] + scrut +
                [T("{")] + pat + [T("=>"), T("ID", name), T(","),
                 T("ID", "_"), T("=>")] + ebody + [T("}"),
                 T(";")], end)
    return ([T("ID", "match")] + scrut + [T("{")] + pat +
            [T("=>"), T("{"), T("}"), T("ID", "_"), T("=>")] +
            ebody + [T("}"), T(";")], end)

def desugar_let_patterns(toks):
    """Rewrite let-patterns onto match, one at a time (inner
    occurrences survive into the next pass)."""
    while True:
        hit = None
        for i, t in enumerate(toks):
            if t[0] != "ID":
                continue
            if t[1] in ("if", "while") and \
                    toks[i + 1][0] == "ID" and \
                    toks[i + 1][1] == "let":
                hit = _lp_rewrite_if_while(toks, i)
                if hit is not None:
                    toks = toks[:i] + hit[0] + toks[hit[1]:]
                    break
                # malformed: leave for the parser, keep scanning
                # past it so a later well-formed one still eats
                continue
            if t[1] == "let":
                hit = _lp_rewrite_let_else(toks, i)
                if hit is not None:
                    toks = toks[:i] + hit[0] + toks[hit[1]:]
                    break
        else:
            return toks
        if hit is None:
            return toks


# ---------- batch7 fam-floatmacro: macro_rules! token expansion
# Simple-form macro_rules (single/multi arm; $x:expr / $x:ident /
# $x:literal / $x:ty / $x:tt; repetition $(...)* / + / ? with an
# optional separator, nested included) expanded at token level
# before parsing, so the expansion walks the existing transpiler.
# Hygiene subset: $x:expr captures are parenthesised (no precedence
# capture) and bindings introduced by the macro body (let/const/for)
# are alpha-renamed fresh per expansion, so they cannot capture or
# collide with caller names; captured fragments keep caller names.
# A body free name still resolves at the call site (deviation from
# Rust hygiene, registered in REJECTS.md). Using $x:expr twice in
# the body duplicates the captured tokens and therefore evaluates
# twice, exactly as textual macro_rules does in Rust.
# #[macro_use] mod { macro_rules! ... } (demo 32) is unwrapped when
# the module holds only macro definitions. matches!(e, pat)
# desugars to a match (scrutinee once). assert!/panic! family is
# handled in the parser (primary), not here, so a user macro_rules
# of the same name wins. Unknown macros stay for the parser's
# MacroUnsupported; a stray $ is MacroDollarUnsupported.
_MAC_FRAGS = ("expr", "ident", "literal", "ty", "tt")
_MAC_ITEM_KW = ("fn", "struct", "enum", "impl", "trait", "const",
                "type", "use", "mod", "static", "pub")

def _mac_tok_eq(a, b):
    return a[0] == b[0] and a[1] == b[1]

def _mac_pat_names(elems):
    names = []
    for el in elems:
        if el[0] == "frag":
            names.append(el[1])
        elif el[0] == "rep":
            names += _mac_pat_names(el[1])
    return names

def _mac_parse_pat(toks, line):
    elems, i = [], 0
    while i < len(toks):
        t = toks[i]
        if t[0] == "$":
            if i + 1 < len(toks) and toks[i + 1][0] == "(":
                end = _lp_match(toks, i + 1)
                if end is None:
                    raise Rt2Sa3Error("MacroPatternUnsupported",
                                      line, "$( unbalanced")
                inner = _mac_parse_pat(toks[i + 2:end], line)
                j, sep = end + 1, None
                if j < len(toks) and toks[j][0] not in ("*", "+", "?"):
                    sep = toks[j]
                    j += 1
                if j >= len(toks) or toks[j][0] not in ("*", "+", "?"):
                    raise Rt2Sa3Error(
                        "MacroPatternUnsupported", line,
                        "$(...) needs a * / + / ? quantifier")
                elems.append(("rep", inner, sep, toks[j][0]))
                i = j + 1
                continue
            if i + 3 < len(toks) and toks[i + 1][0] == "ID" and \
                    toks[i + 2][0] == ":" and toks[i + 3][0] == "ID":
                kind = toks[i + 3][1]
                if kind not in _MAC_FRAGS:
                    raise Rt2Sa3Error(
                        "MacroFragmentUnsupported", toks[i][2],
                        f"${toks[i + 1][1]}:{kind} (only "
                        + "/".join(_MAC_FRAGS) + ")")
                elems.append(("frag", toks[i + 1][1], kind))
                i += 4
                continue
            raise Rt2Sa3Error("MacroPatternUnsupported", t[2],
                              "$ not followed by ( or name:kind")
        elems.append(("lit", t))
        i += 1
    return elems

def _mac_capture_ends(kind, toks, ti):
    n = len(toks)
    if ti >= n:
        return
    t = toks[ti]
    if kind == "ident":
        if t[0] == "ID":
            yield ti + 1
        return
    if kind == "literal":
        if t[0] in ("INT", "FLOAT", "STR", "BSTR") or \
                (t[0] == "ID" and t[1] in ("true", "false")):
            yield ti + 1
        elif t[0] == "-" and ti + 1 < n and \
                toks[ti + 1][0] in ("INT", "FLOAT"):
            yield ti + 2
        return
    if kind == "tt":
        if t[0] in _LET_PAT_OPEN:
            end = _lp_match(toks, ti)
            if end is not None:
                yield end + 1
        elif t[0] not in (")", "]", "}", "EOF"):
            yield ti + 1
        return
    # expr / ty: every end at bracket depth 0, shortest first;
    # backtracking against the rest of the pattern picks the
    # Rust follow-set split. ty also tracks <> nesting.
    depth, adepth, j = 0, 0, ti
    while j < n:
        k = toks[j][0]
        if k in _LET_PAT_OPEN:
            depth += 1
        elif k in (")", "]", "}"):
            if depth == 0:
                break
            depth -= 1
        elif kind == "ty" and k == "<":
            adepth += 1
        elif kind == "ty" and k == ">":
            adepth -= 1
        elif kind == "ty" and k == ">>":
            adepth -= 2
        j += 1
        if depth == 0 and adepth <= 0:
            yield j

def _mac_match(elems, toks, budget):
    """Yield (end_index, bindings) for elems matching a prefix of
    toks. Bindings: name -> ('tok', [toks]) | ('rep', [capture])."""
    def rec(ei, ti, binds):
        budget[0] -= 1
        if budget[0] < 0:
            raise Rt2Sa3Error("MacroMatchUnsupported", toks[0][2]
                              if toks else 1,
                              "macro match budget exceeded")
        if ei == len(elems):
            yield ti, binds
            return
        el = elems[ei]
        if el[0] == "lit":
            if ti < len(toks) and _mac_tok_eq(toks[ti], el[1]):
                yield from rec(ei + 1, ti + 1, binds)
            return
        if el[0] == "frag":
            for end in _mac_capture_ends(el[2], toks, ti):
                nb = dict(binds)
                nb[el[1]] = ("tok", toks[ti:end])
                yield from rec(ei + 1, end, nb)
            return
        # repetition: try to extend first (greedy), then finish
        _tag, inner, sep, quant = el
        names = _mac_pat_names(inner)
        def rep_rec(ti2, iters):
            if quant != "?" or len(iters) < 1:
                start = ti2
                if iters and sep is not None:
                    if ti2 < len(toks) and \
                            _mac_tok_eq(toks[ti2], sep):
                        start = ti2 + 1
                    else:
                        start = None
                if start is not None:
                    for end, ib in _mac_match(inner, toks[start:],
                                              budget):
                        if end == 0 and iters:
                            continue  # no-progress iteration
                        yield from rep_rec(start + end,
                                           iters + [ib])
            if quant in ("*", "?") or iters:
                nb = dict(binds)
                for nm in names:
                    nb[nm] = ("rep", [ib.get(nm, ("tok", []))
                                       for ib in iters])
                yield from rec(ei + 1, ti2, nb)
        yield from rep_rec(ti, [])
    yield from rec(0, 0, {})

def _mac_body_names(toks):
    """$name occurrences in a macro body (any nesting)."""
    names = []
    for i, t in enumerate(toks):
        if t[0] == "$" and i + 1 < len(toks) and \
                toks[i + 1][0] == "ID":
            names.append(toks[i + 1][1])
    return names

def _mac_expand_body(toks, binds, frag_kinds, line):
    out, i = [], 0
    while i < len(toks):
        t = toks[i]
        if t[0] != "$":
            out.append(t)
            i += 1
            continue
        if i + 1 < len(toks) and toks[i + 1][0] == "(":
            end = _lp_match(toks, i + 1)
            if end is None:
                raise Rt2Sa3Error("MacroBodyUnsupported", line,
                                  "$( unbalanced in body")
            inner = toks[i + 2:end]
            j, sep = end + 1, None
            if j < len(toks) and toks[j][0] not in ("*", "+", "?"):
                sep = toks[j]
                j += 1
            if j >= len(toks) or toks[j][0] not in ("*", "+", "?"):
                raise Rt2Sa3Error(
                    "MacroBodyUnsupported", line,
                    "$(...) in body needs a * / + / ? quantifier")
            names = _mac_body_names(inner)
            count = None
            for nm in names:
                cap = binds.get(nm)
                if cap is not None and cap[0] == "rep":
                    count = len(cap[1])
                    break
            if count is None:
                raise Rt2Sa3Error(
                    "MacroRepeatUnsupported", line,
                    "body repetition over a non-repeated "
                    "metavariable")
            for k in range(count):
                sub = dict(binds)
                for nm in names:
                    cap = binds.get(nm)
                    if cap is not None and cap[0] == "rep":
                        sub[nm] = cap[1][k] if k < len(cap[1]) \
                            else ("tok", [])
                if k and sep is not None:
                    out.append(sep)
                out += _mac_expand_body(inner, sub, frag_kinds,
                                        line)
            i = j + 1
            continue
        if i + 1 < len(toks) and toks[i + 1][0] == "ID":
            nm = toks[i + 1][1]
            if nm == "crate":
                out.append(("ID", "crate", t[2]))
                i += 2
                continue
            cap = binds.get(nm)
            if cap is None:
                raise Rt2Sa3Error("MacroVariableUnknown", t[2],
                                  "$" + nm)
            if cap[0] == "rep":
                raise Rt2Sa3Error(
                    "MacroRepeatUnsupported", t[2],
                    f"${nm} is repeated; use it inside $(...)*")
            if frag_kinds.get(nm) == "expr":
                out.append(("(", "(", t[2]))
                out += cap[1]
                out.append((")", ")", t[2]))
            else:
                out += cap[1]
            i += 2
            continue
        raise Rt2Sa3Error("MacroBodyUnsupported", t[2],
                          "$ in macro body")
    return out

def _mac_hygiene(body, all_ids, counter):
    """Alpha-rename let/const/for bindings introduced by the body."""
    declared = []
    for i, t in enumerate(body):
        if t[0] == "ID" and t[1] in ("let", "const", "for"):
            j = i + 1
            if j < len(body) and body[j][0] == "ID" and \
                    body[j][1] == "mut":
                j += 1
            if j < len(body) and body[j][0] == "ID" and \
                    body[j][1] not in declared:
                declared.append(body[j][1])
    if not declared:
        return body
    counter[0] += 1
    ren = {}
    for nm in declared:
        cand = f"__rt_mac{counter[0]}_{nm}"
        while cand in all_ids:
            cand += "_"
        ren[nm] = cand
        all_ids.add(cand)
    out = []
    for i, t in enumerate(body):
        if t[0] == "ID" and t[1] in ren:
            prev = body[i - 1] if i else None
            nxt = body[i + 1] if i + 1 < len(body) else None
            if prev is not None and prev[0] in (".", "::"):
                out.append(t)  # field / method / path segment
                continue
            if nxt is not None and nxt[0] == ":" and \
                    prev is not None and prev[0] in ("{", ","):
                out.append(t)  # struct-literal field name
                continue
            out.append(("ID", ren[t[1]], t[2]))
        else:
            out.append(t)
    return out

def _mac_parse_arms(toks, line):
    arms, i = [], 0
    while i < len(toks):
        if toks[i][0] not in _LET_PAT_OPEN:
            raise Rt2Sa3Error("MacroDefinitionUnsupported",
                              toks[i][2],
                              "arm must start with ( [ or {")
        end = _lp_match(toks, i)
        if end is None:
            raise Rt2Sa3Error("MacroDefinitionUnsupported", line,
                              "unbalanced arm pattern")
        pat = _mac_parse_pat(toks[i + 1:end], toks[i][2])
        i = end + 1
        if i >= len(toks) or toks[i][0] != "=>":
            raise Rt2Sa3Error("MacroDefinitionUnsupported", line,
                              "arm needs =>")
        i += 1
        if i >= len(toks) or toks[i][0] not in _LET_PAT_OPEN:
            raise Rt2Sa3Error("MacroDefinitionUnsupported", line,
                              "arm body must be a delimited group")
        end = _lp_match(toks, i)
        if end is None:
            raise Rt2Sa3Error("MacroDefinitionUnsupported", line,
                              "unbalanced arm body")
        body = toks[i + 1:end]
        i = end + 1
        if i < len(toks) and toks[i][0] in (",", ";"):
            i += 1
        frag_kinds = {}
        def collect(elems):
            for el in elems:
                if el[0] == "frag":
                    frag_kinds[el[1]] = el[2]
                elif el[0] == "rep":
                    collect(el[1])
        collect(pat)
        arms.append((pat, frag_kinds, body))
    if not arms:
        raise Rt2Sa3Error("MacroDefinitionUnsupported", line,
                          "macro_rules with no arms")
    return arms

def _mac_collect(toks):
    """Remove macro_rules definitions (and #[macro_use] modules
    holding only definitions); return ({name: arms}, rest toks)."""
    macros, out, i = {}, [], 0
    def register(name_tok, arms):
        if name_tok[1] in macros:
            raise Rt2Sa3Error("MacroRedefinitionUnsupported",
                              name_tok[2], name_tok[1])
        macros[name_tok[1]] = arms
    def def_at(j):
        """macro_rules ! name group [;] at j -> (name, arms, next)
        or None."""
        if not (toks[j][0] == "ID" and toks[j][1] == "macro_rules"
                and j + 3 < len(toks) and toks[j + 1][0] == "!"
                and toks[j + 2][0] == "ID"
                and toks[j + 3][0] in _LET_PAT_OPEN):
            return None
        end = _lp_match(toks, j + 3)
        if end is None:
            raise Rt2Sa3Error("MacroDefinitionUnsupported",
                              toks[j][2], "unbalanced definition")
        arms = _mac_parse_arms(toks[j + 4:end], toks[j][2])
        nxt = end + 1
        if nxt < len(toks) and toks[nxt][0] == ";":
            nxt += 1
        return toks[j + 2], arms, nxt
    while i < len(toks):
        t = toks[i]
        # #[macro_use] mod m { macro_rules! ... } (demo 32)
        if t[0] == "#" and i + 6 < len(toks) and \
                toks[i + 1][0] == "[" and \
                toks[i + 2][0] == "ID" and \
                toks[i + 2][1] == "macro_use" and \
                toks[i + 3][0] == "]" and \
                toks[i + 4][0] == "ID" and toks[i + 4][1] == "mod" and \
                toks[i + 5][0] == "ID" and toks[i + 6][0] == "{":
            end = _lp_match(toks, i + 6)
            if end is None:
                raise Rt2Sa3Error("MacroUseModUnsupported", t[2],
                                  "unbalanced mod")
            inner, j = toks[i + 7:end], 0
            while j < len(inner):
                if inner[j][0] == "ID" and \
                        inner[j][1] == "macro_rules" and \
                        j + 3 < len(inner) and \
                        inner[j + 1][0] == "!" and \
                        inner[j + 2][0] == "ID" and \
                        inner[j + 3][0] in _LET_PAT_OPEN:
                    e2 = _lp_match(inner, j + 3)
                    if e2 is None:
                        raise Rt2Sa3Error(
                            "MacroUseModUnsupported", t[2],
                            "unbalanced definition in mod")
                    register(inner[j + 2],
                             _mac_parse_arms(inner[j + 4:e2],
                                             inner[j][2]))
                    j = e2 + 1
                    if j < len(inner) and inner[j][0] == ";":
                        j += 1
                    continue
                raise Rt2Sa3Error(
                    "MacroUseModUnsupported", inner[j][2],
                    "#[macro_use] mod holds a non-macro item")
            i = end + 1
            continue
        # #[macro_export] macro_rules! ...
        if t[0] == "#" and i + 3 < len(toks) and \
                toks[i + 1][0] == "[" and \
                toks[i + 2][0] == "ID" and \
                toks[i + 2][1] == "macro_export" and \
                toks[i + 3][0] == "]" and \
                def_at(i + 4) is not None:
            name_tok, arms, nxt = def_at(i + 4)
            register(name_tok, arms)
            i = nxt
            continue
        hit = def_at(i)
        if hit is not None:
            name_tok, arms, nxt = hit
            register(name_tok, arms)
            i = nxt
            continue
        # do not collect definitions inside a macro invocation
        # group (they belong to that macro's expansion)
        if t[0] == "ID" and i + 2 < len(toks) and \
                toks[i + 1][0] == "!" and \
                toks[i + 2][0] in _LET_PAT_OPEN:
            end = _lp_match(toks, i + 2)
            if end is not None:
                out += toks[i:end + 1]
                i = end + 1
                continue
        out.append(t)
        i += 1
    return macros, out

def _mac_top_semis(toks):
    semis, depth = [], 0
    for i, t in enumerate(toks):
        if t[0] in _LET_PAT_OPEN:
            depth += 1
        elif t[0] in (")", "]", "}"):
            depth -= 1
        elif t[0] == ";" and depth == 0:
            semis.append(i)
    return semis

def expand_macros(toks):
    macros, toks = _mac_collect(toks)
    all_ids = {t[1] for t in toks if t[0] == "ID"} | set(macros)
    counter = [0]
    for _depth in range(64):
        hit = None
        for i, t in enumerate(toks):
            if t[0] != "ID":
                continue
            # invocation: [path ::] name ! group
            j, name = i, t[1]
            while j + 2 < len(toks) and toks[j + 1][0] == "::" and \
                    toks[j + 2][0] == "ID":
                j += 2
                name = toks[j][1]
            if j + 2 < len(toks) and toks[j + 1][0] == "!" and \
                    toks[j + 2][0] in _LET_PAT_OPEN and \
                    (name in macros or
                     (name == "matches" and j == i)):
                end = _lp_match(toks, j + 2)
                if end is None:
                    raise Rt2Sa3Error("MacroInvocationUnsupported",
                                      t[2], name + "! unbalanced")
                hit = (i, j, name, end)
                break
        if hit is None:
            break
        i, j, name, end = hit
        args = toks[j + 3:end]
        line = toks[j][2]
        prev = toks[i - 1] if i else None
        nxt = toks[end + 1] if end + 1 < len(toks) else None
        expr_pos = prev is not None and (
            prev[0] in ("=", "(", "[", ",", "=>", "+", "-", "*",
                        "/", "%", "<", ">", "<=", ">=", "==", "!=",
                        "&", "|", "^", "&&", "||", "!", "?", ":",
                        "<<", ">>", "+=", "-=", "*=", "/=", "%=") or
            (prev[0] == "ID" and prev[1] in ("return", "if",
                                             "while", "match",
                                             "for")))
        if name == "matches" and name not in macros:
            # matches!(scrut, pat) -> (match scrut { pat => true,
            # _ => false }); scrutinee evaluated once by match
            depth, comma = 0, None
            for k, at in enumerate(args):
                if at[0] in _LET_PAT_OPEN:
                    depth += 1
                elif at[0] in (")", "]", "}"):
                    depth -= 1
                elif at[0] == "," and depth == 0:
                    comma = k
                    break
            if comma is None or comma == 0 or \
                    comma == len(args) - 1:
                raise Rt2Sa3Error("MacroMatchesUnsupported", line,
                                  "matches!(expr, pattern)")
            scrut, pat = args[:comma], args[comma + 1:]
            if pat and pat[-1][0] == ",":
                pat = pat[:-1]
            # payload literal patterns (demo 92 Some(42)) are not
            # match patterns here: bind a fresh name and compare
            conds, k = [], 0
            while k < len(pat):
                if pat[k][0] == "ID" and k + 1 < len(pat) and \
                        pat[k + 1][0] == "(":
                    close = _lp_match(pat, k + 1)
                    if close is not None:
                        inner = pat[k + 2:close]
                        parts, depth, start = [], 0, 0
                        for m, at in enumerate(inner):
                            if at[0] in _LET_PAT_OPEN:
                                depth += 1
                            elif at[0] in (")", "]", "}"):
                                depth -= 1
                            elif at[0] == "," and depth == 0:
                                parts.append(inner[start:m])
                                start = m + 1
                        parts.append(inner[start:])
                        rebuilt = []
                        for part in parts:
                            lit = part if len(part) == 1 and \
                                part[0][0] in ("INT", "STR",
                                               "BSTR") or \
                                len(part) == 1 and \
                                part[0][0] == "ID" and \
                                part[0][1] in ("true", "false") \
                                else part if len(part) == 2 and \
                                part[0][0] == "-" and \
                                part[1][0] == "INT" else None
                            if lit is not None:
                                counter[0] += 1
                                nm = f"matches_bind{counter[0]}"
                                while nm in all_ids:
                                    nm += "_"
                                all_ids.add(nm)
                                conds.append(
                                    [("ID", nm, line),
                                     ("==", "==", line)] + lit)
                                rebuilt.append(
                                    [("ID", nm, line)])
                            else:
                                rebuilt.append(part)
                        flat = []
                        for idx, part in enumerate(rebuilt):
                            if idx:
                                flat.append((",", ",", line))
                            flat += part
                        pat = pat[:k + 2] + flat + pat[close:]
                        k = k + 2 + len(flat) + 1
                        continue
                k += 1
            T = lambda k, v=None: (k, v if v is not None else k,
                                   line)
            arm_val = [T("ID", "true")]
            if conds:
                arm_val = []
                for idx, cond in enumerate(conds):
                    if idx:
                        arm_val.append(T("&&"))
                    arm_val += [T("(")] + cond + [T(")")]
            expansion = [T("("), T("ID", "match")] + scrut + \
                [T("{" )] + pat + \
                [T("=>")] + arm_val + [T(","),
                 T("ID", "_"), T("=>"), T("ID", "false"),
                 T("}"), T(")")]
            toks = toks[:i] + expansion + toks[end + 1:]
            continue
        expansion = None
        for pat, frag_kinds, body in macros[name]:
            budget = [200000]
            for endpos, binds in _mac_match(pat, args, budget):
                if endpos == len(args):
                    expansion = _mac_expand_body(
                        _mac_hygiene(body, all_ids, counter),
                        binds, frag_kinds, line)
                    break
            if expansion is not None:
                break
        if expansion is None:
            raise Rt2Sa3Error("MacroNoArmMatch", line,
                              name + "! no arm matches")
        # classify the expansion: item splice / statement splice
        # / parenthesised expression
        drop_semi = False
        if not expansion:
            expansion = [("(", "(", line), ("INT", "0", line),
                         (")", ")", line)]
        elif expansion[0][0] == "ID" and \
                expansion[0][1] in _MAC_ITEM_KW and not expr_pos:
            drop_semi = nxt is not None and nxt[0] == ";"
        elif expansion[0][0] == "{" and not expr_pos and \
                _lp_match(expansion, 0) == len(expansion) - 1:
            # {{ stmts }} invoked as a statement: splice the
            # block body (bob cat!/free! shape); in expression
            # position it stays a parenthesised block expression
            expansion = expansion[1:-1]
            if expansion and expansion[-1][0] != ";":
                expansion = expansion + [(";", ";", line)]
            drop_semi = nxt is not None and nxt[0] == ";"
        elif _mac_top_semis(expansion):
            if expr_pos:
                raise Rt2Sa3Error(
                    "MacroBodyUnsupported", line,
                    name + "! expands to statements in an "
                    "expression position (block expression not "
                    "modelled)")
            if expansion[-1][0] != ";":
                expansion = expansion + [(";", ";", line)]
            drop_semi = nxt is not None and nxt[0] == ";"
        else:
            expansion = [("(", "(", line)] + expansion + \
                [(")", ")", line)]
        rest = toks[end + 2:] if drop_semi else toks[end + 1:]
        toks = toks[:i] + expansion + rest
    else:
        raise Rt2Sa3Error("MacroRecursionUnsupported",
                          toks[0][2] if toks else 1,
                          "macro expansion depth 64 exceeded")
    for t in toks:
        if t[0] == "$":
            raise Rt2Sa3Error("MacroDollarUnsupported", t[2],
                              "$ outside a macro definition")
    return toks


class Parser:
    def __init__(self, toks):
        self.toks, self.i = toks, 0
        self.fns = {}          # name -> arity
        self.out = []
        self.tmp = 0
        self.sc_count = 0      # &&/|| seen (for const reject naming)
        self.enums = {}        # enum name -> {variant: int value}
        self.enum_order = []   # enum names in source decl order
        self.variant_of = {}   # variant name -> (enum name, int value)
        self.scopes = []       # [{binding name: emitted name}]
        self.all_ids = {t[1] for t in toks if t[0] == "ID"}
        self.rename_cache = {}
        self.structs = {}      # struct name -> [(field, sa3 type)]
        self.derives = {}      # struct name -> {derived trait names}
        self.pending_derives = []  # (trait, line) awaiting a struct
        self.declared = set()  # struct names whose decl item was parsed
        self.decl_out = []     # sa3 struct decls, hoisted above fns
        self.env_stack = [{}]  # var -> struct name or None (scalar)
        self.temp_ty = {}      # hoisted literal temp -> struct name
        self.temp_given = {}   # literal temp -> {field: expr text}
        self.no_struct_lit = False  # inside if/while cond (block brace)
        self.consts = set()    # const names seen (pattern case vs binding)
        self.const_vals = {}   # const name -> int value when literal
        self.ctx = []          # ('loop',) | ('match', flag-or-None)
        self.arm_tail = None   # {result, has_value} in a match arm block
        self.match_count = 0
        self.block_kinds = []  # 'fn' | 'block'
        self.loops = []        # alias view: ctx loop-kind entries
        self.expired_for = set()
        self.binding_kinds = []  # [{name: plain|for_immut|for_mut}]
        # batch3 state
        self.aliases = {}      # type alias -> target type name
        self.tuples = {}       # agg base -> arity
        self.arrays = {}       # agg base -> length
        self.agg_mut = {}      # agg base -> bool
        self.methods = {}      # (struct, name) -> dict(mangled, arity, self_kind)
        self.generic_fns = {}  # name -> dict(params, index, arity)
        self.type_params = set()
        self.self_info = None  # (struct, self_kind, {field: param})
        self.mono_done = set()
        # batch4 state
        self.enum_payloads = {}  # enum -> {variant: (arity, fields|None)}
        self.payload_enums = set()  # enums with any payload variant
        self.builtins = {}     # "Option"/"Result" -> {variant:(tag,arity)}
        self.payloads = {}     # agg base -> (enum name, nslots)
        self.fn_sigs = {}      # fn name -> [param kind tuples]
        self.closure_defs = {} # emitted marker -> closure info dict
        self.closure_out = []  # generated closure fn lines
        self.closure_count = 0
        self.closure_stack = []  # active closure parse contexts
        self.closure_fns = {}  # fn with closure param -> dict(index,sig)
        self.closure_spec_done = {}  # (fn, closure mangled) -> mangled
        # batch8 fam-dyn state: dyn/impl Trait bindings are
        # concrete struct bases marked here (trait name), so
        # field access / non-trait methods / value escape stay
        # loud; spec_done caches fn/method specialisations by
        # (owner key, per-param concrete key tuple); dynvecs
        # holds Vec<dyn Fn> flat tag+capture-slot bindings.
        self.dyn_bases = {}    # struct base -> trait name
        self.dyn_forms = {}    # struct base -> ref|impl
        self.spec_done = {}    # spec key -> (mangled, [extra])
        self.dynvecs = {}      # base -> dict(arity, ret,
                               # closures, mut, called)
        self.dyn_dummy = {}    # trait -> dummy struct name
        self.match_scrut = None  # (kind, enum, base) while parsing arms
        self.struct_bases = {}  # emitted struct base -> struct name
        self._pat_binds = []
        # batch5 merged fam-ret + fam-try state. ONE return
        # mechanism (fam-ret aggregate flattening); fam-try's
        # `?` reads the same context through cur_ret/cur_out,
        # kept in sync with the innermost ret_ctx_stack entry:
        # cur_ret is "Option"/"Result" iff that entry's kind is
        # ("payload", builtin), cur_out is its out-ptr name.
        self.fn_ret = {}       # free fn name -> agg kind or None
        self.ret_ctx_stack = []  # [{kind, out, name}] innermost last
        self.current_impl = None  # struct name for `Self` in ty()
        self.cur_ret = None    # "Option"/"Result" inside such a fn
        self.cur_out = None    # hidden out-ptr param name there
        self.paren_operand = 0  # inside (payload)? / (payload).m()
        self.agg_expr_depth = 0  # >0 inside agg_value_elems expr:
        # a materialised payload base may escape atom() there
        # (let/return/arg aggregate contexts), scalar contexts
        # keep atom()'s PayloadValueUnsupported reject
        self.strings = {}      # slot base -> "String"|"str"|"bytes"
        self.string_lits = {}  # slot base -> literal bytes
        self.stop_at_bytes = False  # for-iterable .bytes() cut
        self.vecs = {}         # agg base -> cap (VEC_CAP)
        self.vec_builtin = True  # off if file defines Vec itself
        self.conts = {}        # agg base -> "hashmap"|"hashset"
        # off per name if the file defines HashMap/HashSet itself
        self.cont_builtin = {n: True for n in
                             ("HashMap", "HashSet", "BTreeMap",
                              "VecDeque", "Duration", "Path",
                              "PathBuf")}
        self.ordering_builtin = False  # batch8: Ordering enum
        self.mem_imports = set()  # use std::mem::replace; etc
        # batch6 fam-cont-b: slice bases also live in self.vecs
        # (same 17-slot layout); membership here marks the
        # binding read-only (no push/pop/index-write/capacity)
        self.slices = set()    # agg bases that are &[i64]
        self.nested = {}       # agg base -> nested kind (batch7)
        # vec temps materialised from v[i] (vecvec index read):
        # snapshot copies, mutating them must not silently
        # diverge from the source inner Vec
        self.nested_snap = set()
        # batch5 fam-trait state
        self.traits = {}       # trait -> {methods, order, line}
        self.trait_impls = {}  # (trait, struct) -> {methods, line}
        self.cur_impl_struct = None  # struct of fn_item being parsed
        # batch6 fam-borrow state
        self.refs = {}         # marker -> ref binding info dict
        self.ref_count = 0
        self.live_borrows = []  # {root, mut, scope, marker}
        self.binding_mut = {}  # id(scope) -> (scope, {name: mut})
        self.struct_mut = {}   # emitted struct base -> mut bool
        self.base_root = {}    # emitted struct base -> root key
        self.self_ptr = None   # &mut self ptr param name
        # batch7 fam-floatmacro state
        self.io_imports = set()  # names from use std::io::{..}
        self.io_errors = set()  # emitted names holding an
        # std::io::Error kind-code word (e.kind() is only legal
        # on these; a plain scalar .kind() stays loud)
        self.float_texts = {}  # emitted name -> f64|f32|flex
        self.float_lits = {}   # literal temp -> numeric text
        self.fn_float_ret = {}  # free fn name -> width

    def peek(self, k=0):
        return self.toks[min(self.i + k, len(self.toks) - 1)]
    def next(self):
        t = self.toks[self.i]; self.i += 1; return t
    def expect(self, kind):
        t = self.next()
        if t[0] != kind:
            raise Rt2Sa3Error("Expected", t[2], f"{kind} got {t[1]!r}")
        return t
    def accept(self, kind, val=None):
        t = self.peek()
        if t[0] == kind and (val is None or t[1] == val):
            self.i += 1; return t
        return None
    def at_kw(self, kw):
        t = self.peek(); return t[0] == "ID" and t[1] == kw

    def expect_gt(self):
        """Consume one `>` of a generic close, splitting a lexed
        `>=` / `>>` / `>>=` token (`Vec<i64>=vec![..]` and nested
        `Option<Vec<i64>>` have no spaces to lean on)."""
        t = self.peek()
        if t[0] == ">":
            self.next(); return
        split = {">=": "=", ">>": ">", ">>=": ">="}.get(t[0])
        if split is None:
            raise Rt2Sa3Error("Expected", t[2],
                              f"> got {t[1]!r}")
        self.toks[self.i] = (split, split, t[2])

    def fresh(self):
        while True:
            self.tmp += 1
            name = f"__rt_t{self.tmp}"
            if name not in self.all_ids and name not in self.variant_of:
                return name


    # ---------- batch7 fam-floatmacro: float (SA has true float
    # instructions fadd/fsub/fmul/fdiv/fneg/fcmp_*/sitofp/uitofp/
    # fptosi, verified on sa-baseline-ffd5d860; the sa3 expander
    # rejects float literals FloatOutOfScope and has no float
    # operators, so float ops are emitted through its @sa: verbatim
    # block into pre-statements and the result temp is registered
    # here by emitted name. SA float is one width (f64): an f32
    # parameter does not round (verified), so f32 is modelled
    # exactly only where compile-time rounding suffices -- f32
    # literals (rounded here, then exact in f64), f32 bindings /
    # params / returns carrying such values, f32 comparisons
    # (exact) and f32 -> f64 cast. f32 arithmetic and f64 -> f32
    # cast need runtime rounding SA does not offer and reject
    # loudly instead of approximating in f64. Unsuffixed literals
    # are 'flex' until a context fixes f64 (default) or f32
    # (literal re-rounded). Float bindings get fresh emitted
    # names so the registry can never go stale under shadowing.
    def float_core(self, text):
        return text.strip().strip("()")

    def float_of(self, text):
        if not isinstance(text, str):
            return None
        return self.float_texts.get(self.float_core(text))

    def float_emit(self, pre, instr, width):
        tmp = self.fresh()
        pre.append("@sa:")
        pre.append(f" {tmp} = {instr}")
        if width is not None:
            self.float_texts[tmp] = width
        return tmp

    @staticmethod
    def _f32_literal_text(text):
        import struct as _struct
        val = _struct.unpack(
            "f", _struct.pack("f", float(text)))[0]
        return repr(val)

    def float_literal(self, pre, tok):
        raw = tok[1]
        width = "flex"
        for suf in ("f16", "f32", "f64", "f128"):
            if raw.endswith(suf):
                if suf in ("f16", "f128"):
                    raise Rt2Sa3Error("FloatWidthUnsupported",
                                      tok[2], suf)
                width = suf
                raw = raw[:-len(suf)]
                break
        try:
            val = float(raw)
        except ValueError:
            raise Rt2Sa3Error("FloatLiteralUnsupported", tok[2],
                              tok[1])
        if val in (float("inf"), float("-inf")):
            raise Rt2Sa3Error(
                "FloatLiteralOutOfRange", tok[2],
                tok[1] + " overflows f64 (SA has no inf literal)")
        text = raw
        if text.endswith("."):
            text += "0"
        if "." not in text and "e" not in text and \
                "E" not in text:
            text += ".0"
        if width == "f32":
            if abs(val) > 3.4028235e38:
                raise Rt2Sa3Error(
                    "FloatLiteralOutOfRange", tok[2],
                    tok[1] + " overflows f32")
            text = self._f32_literal_text(text)
        tmp = self.float_emit(pre, text, width)
        self.float_lits[tmp] = raw
        return tmp

    def float_copy(self, pre, text):
        core = self.float_core(text)
        tmp = self.float_emit(pre, f"fsub {core}, 0.0",
                              self.float_texts[core])
        if core in self.float_lits:
            self.float_lits[tmp] = self.float_lits[core]
        return tmp

    def coerce_float(self, pre, text, want, line, what):
        """Float expr text in a want-width context; returns the
        core temp name. Only flex-literal inference coerces;
        f32 <-> f64 needs an explicit cast, as in Rust."""
        w = self.float_of(text)
        if w is None:
            raise Rt2Sa3Error(
                "FloatTypeMismatch", line,
                f"{what}: integer where {want} is required")
        core = self.float_core(text)
        if w == want:
            return core
        if w == "flex":
            if want == "f64":
                self.float_texts[core] = "f64"
                return core
            if core in self.float_lits:
                return self.float_emit(
                    pre,
                    self._f32_literal_text(self.float_lits[core]),
                    "f32")
        raise Rt2Sa3Error(
            "FloatTypeMismatch", line,
            f"{what}: {w} where {want} is required "
            "(cast explicitly)")

    def float_binop(self, pre, op, lhs, rhs, line):
        lw, rw = self.float_of(lhs), self.float_of(rhs)
        if lw is None or rw is None:
            raise Rt2Sa3Error(
                "FloatTypeMismatch", line,
                f"{op} between float and integer")
        if op == "%":
            raise Rt2Sa3Error(
                "FloatRemUnsupported", line,
                "SA has no float remainder instruction")
        if op in ("<<", ">>", "&", "|", "^"):
            raise Rt2Sa3Error("FloatOpUnsupported", line, op)
        lc, rc = self.float_core(lhs), self.float_core(rhs)
        if op in ("+", "-", "*", "/"):
            if lw == "f32" or rw == "f32":
                raise Rt2Sa3Error(
                    "Float32ArithUnsupported", line,
                    "SA float is f64-width and does not round "
                    "to f32; cast to f64 explicitly")
            instr = {"+" : "fadd", "-": "fsub", "*": "fmul",
                     "/": "fdiv"}[op]
            return self.float_emit(pre, f"{instr} {lc}, {rc}",
                                   "f64")
        # comparisons: f32 operands compare exactly in f64
        if (lw == "f32") != (rw == "f32"):
            other, ow = (rhs, rw) if lw == "f32" else (lhs, lw)
            if ow == "flex" and \
                    self.float_core(other) in self.float_lits:
                rounded = self.float_emit(
                    pre, self._f32_literal_text(
                        self.float_lits[self.float_core(other)]),
                    "f32")
                if lw == "f32":
                    rc = rounded
                else:
                    lc = rounded
            else:
                raise Rt2Sa3Error(
                    "FloatTypeMismatch", line,
                    f"{op} between f32 and {ow}")
        instr = {"==": "fcmp_eq", "!=": "fcmp_ne",
                 "<": "fcmp_lt", "<=": "fcmp_le",
                 ">": "fcmp_gt", ">=": "fcmp_ge"}[op]
        return self.float_emit(pre, f"{instr} {lc}, {rc}", None)

    def declare_float(self, name, line, mut, width):
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        emitted = self.fresh().replace("__rt_t", "__rt_f")
        if self.scopes:
            self.scopes[-1][name] = emitted
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(emitted)
        if self.binding_kinds:
            self.binding_kinds[-1][name] = "plain"
        self._record_mut(name, mut)
        self.float_texts[emitted] = width
        return emitted

    def float_ret_at(self, idx):
        """f32/f64 return width at token idx (past param close),
        or None; alias-resolved."""
        toks = self.toks
        if idx + 1 >= len(toks) or toks[idx][0] != "->":
            return None
        t = toks[idx + 1]
        if t[0] != "ID":
            return None
        name = self._resolve_alias(t[1])
        return name if name in ("f32", "f64") else None

    def float_ret_of_vals(self, vals):
        if not vals:
            return None
        name = self._resolve_alias(vals[0])
        return name if name in ("f32", "f64") and \
            len(vals) == 1 else None


    # ---------- enum registry / binding scopes (fam3)
    def renamed(self, name):
        """Emitted name for a binding that shadows a bare variant.
        sa3 keeps bare variants in a global const table, so a plain
        `let Green = ...` would be ImmutableAssign there; rename."""
        if name not in self.rename_cache:
            cand, k = f"__rt_var_{name}", 1
            while cand in self.all_ids or cand in self.variant_of \
                    or cand in self.enums:
                k += 1; cand = f"__rt_var_{name}_{k}"
            self.rename_cache[name] = cand
        return self.rename_cache[name]

    def _record_mut(self, name, mut):
        if mut is not None and self.scopes:
            scope = self.scopes[-1]
            entry = self.binding_mut.setdefault(id(scope),
                                                (scope, {}))
            entry[1][name] = mut

    def declare(self, name, line, mut=None):
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        emitted = self.renamed(name) if name in self.variant_of else name
        if self.scopes:
            self.scopes[-1][name] = emitted
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(emitted)
        if self.binding_kinds:
            self.binding_kinds[-1][name] = "plain"
        self._record_mut(name, mut)
        return emitted

    def declare_struct(self, name, line, sname, mut=None):
        # registry filled below once emitted name exists
        # Every struct binding gets a fresh emitted name: rebinding
        # a live stack struct under the same SA register is
        # RegisterRedefinition (shadow let), so alpha-rename.
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        emitted = self.fresh().replace("__rt_t", "__rt_s")
        if self.scopes:
            self.scopes[-1][name] = emitted
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(emitted)
        self.env_stack[-1][name] = sname
        self.env_stack[-1][emitted] = sname
        self.struct_bases[emitted] = sname
        self._record_mut(name, mut)
        if mut is not None:
            self.struct_mut[emitted] = mut
        if self.scopes:
            self.base_root[emitted] = ("bind", self.scopes[-1],
                                       name)
        return emitted

    # ---------- batch3 aggregates: tuple / fixed array flatten
    # to scalar component lets base_0..base_{n-1}; the binding name
    # maps (scopes) to a fresh base, components are real sa3 lets.
    def declare_agg(self, name, line, kind, n, mut):
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        base = self.fresh().replace("__rt_t", "__rt_u")
        if self.scopes:
            self.scopes[-1][name] = base
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(base)
        if self.binding_kinds:
            self.binding_kinds[-1][name] = "plain"
        self.env_stack[-1][name] = None
        (self.tuples if kind == "tuple" else self.arrays)[base] = n
        self.agg_mut[base] = mut
        return base

    def lookup_agg(self, name):
        emitted = self.lookup_local(name)
        if emitted is None:
            return None, None, None
        if emitted in self.tuples:
            return emitted, "tuple", self.tuples[emitted]
        if emitted in self.arrays:
            return emitted, "array", self.arrays[emitted]
        return None, None, None

    def check_container_borrow(self, line, what):
        """Reference stored into a container slot: loud."""
        t = self.peek()
        if t[0] in ("&", "&&") and not \
                self._str_ahead_at(self.i + 1):
            raise Rt2Sa3Error(
                "BorrowContainerUnsupported", line,
                f"{what}: reference stored in a container")
        if t[0] == "ID" and \
                self.lookup_ref(t[1])[0] is not None and \
                self.peek(1)[0] in (",", ")", "]", "}"):
            raise Rt2Sa3Error(
                "BorrowContainerUnsupported", line,
                f"{what}: reference stored in a container")

    def agg_elems(self, pre, kind, line):
        """Parse a tuple/array literal at the cursor (let/assign/
        destructure position only); return element expr texts."""
        open_k, close_k = ("(", ")") if kind == "tuple" else ("[", "]")
        self.expect(open_k)
        elems = []
        if self.peek()[0] != close_k:
            while True:
                if kind == "array" and self.peek()[0] == "[":
                    raise Rt2Sa3Error("ArrayNestedUnsupported", line)
                self.check_container_borrow(line, kind)
                e = self.expr(pre)
                self.check_scalar(e, line, "aggregate element")
                if self.float_of(e) is not None:
                    raise Rt2Sa3Error(
                        "FloatValueUnsupported", line,
                        f"{kind} of float not modelled")
                if self.ty_of(e) is not None:
                    raise Rt2Sa3Error("AggElemStructUnsupported", line, e)
                if self.agg_kind_of_text(e) is not None:
                    raise Rt2Sa3Error("AggElemAggUnsupported", line, e)
                elems.append(e)
                if kind == "array" and self.peek()[0] == ";":
                    raise Rt2Sa3Error("ArrayRepeatUnsupported", line,
                                      "[v; n] repeat form")
                if not self.accept(","): break
                if self.peek()[0] == close_k: break
        self.expect(close_k)
        if kind == "tuple" and len(elems) < 2:
            raise Rt2Sa3Error("TupleArityUnsupported", line,
                              "tuple needs >= 2 elements")
        if kind == "array" and not elems:
            raise Rt2Sa3Error("ArrayEmptyUnsupported", line)
        return elems

    def agg_bind_lines(self, pad, kw, base, pre, elems):
        lines = [pad + l for l in pre]
        for i, e in enumerate(elems):
            lines.append(f"{pad}{kw} {base}_{i} = ({e}) + 0")
        return lines

    def agg_store_lines(self, pad, base, pre, elems, line):
        if not self.agg_mut.get(base, False):
            raise Rt2Sa3Error("ImmutableAssign", line,
                              "aggregate binding is immutable")
        lines = [pad + l for l in pre]
        for i, e in enumerate(elems):
            lines.append(f"{pad}{base}_{i} = ({e}) + 0")
        return lines

    def array_select(self, pre, base, n, idx_text, line):
        """Variable-index read: if-chain select + div-by-zero trap
        on out-of-bounds (rt panics; never a silent default)."""
        idx = idx_text
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", idx):
            idx = self.fresh()
            pre.append(f"let {idx} = {idx_text}")
        res, ok = self.fresh(), self.fresh_flag()
        pre.append(f"let mut {res} = 0")
        pre.append(f"let mut {ok} = 0")
        for i in range(n):
            pre.append(f"if {idx} == {i} {{")
            pre.append(f" {res} = {base}_{i} + 0")
            pre.append(f" {ok} = 1")
            pre.append("}")
        trap = self.fresh()
        pre.append(f"if {ok} == 0 {{")
        pre.append(f" let {trap} = 1 / 0")
        pre.append("}")
        return f"({res} + 0)"

    def struct_field_stores(self, pad, pre, emitted, sname, given):
        # p = P { .. } on an existing binding: field-wise stores.
        # Immutable receiver is caught by sa3 ImmutableAssign on
        # the first field store, same as a field write.
        lines = [pad + l for l in pre]
        for f, _ in self.structs[sname]:
            v = given[f]
            if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", v):
                tmp = self.fresh()
                lines.append(f"{pad}let {tmp} = {v}")
                v = tmp
            lines.append(f"{pad}{emitted}.{f} = {v}")
        return lines

    # ---------- batch4: payload enums / Option / Result flatten
    # A payload value is tag slot + payload slots base_0..base_{n-1}
    # (n = 1 + max variant arity), same agg machinery as tuple/array.
    def is_payload_enum(self, name):
        return name in self.payload_enums or name in self.builtins

    def variant_info(self, ename, var):
        """(tag, arity, fields|None) or None."""
        if ename in self.builtins:
            v = self.builtins[ename].get(var)
            return (v[0], v[1], None) if v else None
        if ename in self.enums and var in self.enums[ename]:
            ar, fl = self.enum_payloads[ename][var]
            return self.enums[ename][var], ar, fl
        return None

    def payload_slots(self, ename):
        if ename in self.builtins:
            return 1 + max(a for _, a in self.builtins[ename].values())
        return 1 + max(a for a, _ in self.enum_payloads[ename].values())

    def payload_variants(self, ename):
        if ename in self.builtins:
            return set(self.builtins[ename])
        return set(self.enums.get(ename, ()))

    def declare_payload(self, name, line, ename, mut):
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        base = self.fresh().replace("__rt_t", "__rt_u")
        if self.scopes:
            self.scopes[-1][name] = base
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(base)
        if self.binding_kinds:
            self.binding_kinds[-1][name] = "plain"
        self.env_stack[-1][name] = None
        self.payloads[base] = (ename, self.payload_slots(ename))
        self.agg_mut[base] = mut
        return base

    def lookup_payload_var(self, name):
        emitted = self.lookup_local(name)
        if emitted is not None and emitted in self.payloads:
            ename, n = self.payloads[emitted]
            return emitted, ename, n
        return None, None, None

    # ---------- batch5 fam-string: flat fixed-cap string
    # Value = 33 i64 slots base_0..base_32 (len + 32 byte slots),
    # aggregate kind ("string", "String"|"str"|"bytes").
    # A string value in expression position is the marker text
    # `base` (not a real sa3 var); scalar contexts must reject it
    # (check_scalar / reject_agg_scalar), string contexts copy
    # the slots. Parameters flatten to 33 slots; returns use
    # the fam-ret agg ABI (slot0=len in the return word,
    # slots[1:] via hidden out-ptr), like struct/payload.
    def declare_string(self, name, line, kind, mut):
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        base = self.fresh().replace("__rt_t", "__rt_u")
        if self.scopes:
            self.scopes[-1][name] = base
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(base)
        if self.binding_kinds:
            self.binding_kinds[-1][name] = "plain"
        self.env_stack[-1][name] = None
        self.strings[base] = kind
        self.agg_mut[base] = mut
        return base

    def lookup_string(self, name):
        emitted = self.lookup_local(name)
        if emitted is not None and emitted in self.strings:
            return emitted, self.strings[emitted]
        return None, None

    def is_string_text(self, text):
        core = text.strip().strip("()")
        return core if core in self.strings else None

    def check_scalar(self, text, line, what="value"):
        if text.strip().strip("()") in self.refs:
            raise Rt2Sa3Error(
                "BorrowEscapeUnsupported", line,
                f"{what}: reference value escapes; "
                "dereference it or pass it as a borrow")
        if self.is_string_text(text) is not None:
            raise Rt2Sa3Error("StringTypeMismatch", line,
                              f"{what}: string where a scalar "
                              "is required")

    def string_slots(self, base):
        return [f"{base}_{i}" for i in range(STR_SLOTS)]

    def materialize_string(self, pre, slot_texts, kind):
        base = self.fresh().replace("__rt_t", "__rt_u")
        self.strings[base] = kind
        self.agg_mut[base] = True
        for i, v in enumerate(slot_texts):
            pre.append(f"let mut {base}_{i} = ({v}) + 0")
        return base

    def literal_string(self, pre, tok):
        data = tok[1]
        if len(data) > STR_CAP:
            raise Rt2Sa3Error(
                "StringCapExceeded", tok[2],
                f"literal is {len(data)} bytes, cap is {STR_CAP}; "
                "no silent truncation")
        slots = [str(len(data))] + [str(b) for b in data]
        slots += ["0"] * (STR_SLOTS - len(slots))
        base = self.materialize_string(
            pre, slots, "bytes" if tok[0] == "BSTR" else "str")
        self.string_lits[base] = bytes(data)
        return base

    def copy_string(self, pre, src_base, kind):
        return self.materialize_string(
            pre, self.string_slots(src_base), kind)

    def check_string_kind(self, want, got, line, what):
        if want is None or want == got:
            return
        if want == "str" and got == "String":
            return  # &String -> &str coercion, flat copy here
        raise Rt2Sa3Error("StringTypeMismatch", line,
                          f"{what}: {got} where {want} is required")

    def parse_string_expr(self, pre, want, line, what):
        """Parse a string-valued expression at the cursor (literal,
        var copy, &var, String::from/new, to_string/to_owned/clone,
        string-returning call, String + &str concat); return its
        slot base. Anything scalar is a loud mismatch."""
        e = self.expr(pre)
        base = self.is_string_text(e)
        if base is None:
            raise Rt2Sa3Error("StringTypeMismatch", line,
                              f"{what}: expected a string value")
        self.check_string_kind(want, self.strings[base], line, what)
        return base

    def _str_ahead_at(self, j):
        """Is there a string primary at token index j?"""
        toks = self.toks
        if j >= len(toks):
            return False
        t = toks[j]
        if t[0] in ("STR", "BSTR"):
            return True
        if t[0] in ("&", "("):
            return self._str_ahead_at(j + 1)
        if t[0] != "ID":
            return False
        if t[1] == "String" and toks[j+1][0] == "::":
            return True
        if self.lookup_string(t[1])[0] is not None:
            return True
        if toks[j+1][0] == "(" and \
                (self.fn_ret.get(t[1]) or (None,))[0] == "string":
            return True
        info = self.resolve_closure(t[1])
        if info is not None and toks[j+1][0] == "(" and \
                (info.get("ret") or (None,))[0] == "string":
            return True
        return False

    def string_let_ahead(self, terms=(";", "+")):
        """let-init shape is a string value (vs s.len() / s == t
        scalar shapes): string primary, optional to_string/
        to_owned/clone postfix, then a terminator in `terms`
        (`;`/`+` concat for let; tail/arm forms pass more)."""
        toks, j = self.toks, self.i
        if toks[j][0] == "&":
            j += 1
        t = toks[j]
        if t[0] in ("STR", "BSTR"):
            j += 1
        elif t[0] == "ID" and t[1] == "String" and \
                toks[j+1][0] == "::":
            j += 2
            if toks[j][0] != "ID":
                return False
            j += 1
            if toks[j][0] != "(":
                return False
            j = self._skip_parens(j)
        elif t[0] == "ID" and self.lookup_string(t[1])[0] and \
                toks[j+1][0] != "(":
            j += 1
        elif t[0] == "ID" and toks[j+1][0] == "(" and (
                (self.fn_ret.get(t[1]) or (None,))[0] == "string"
                or ((self.resolve_closure(t[1]) or {}).get("ret")
                    or (None,))[0] == "string"):
            j = self._skip_parens(j + 1)
        elif t[0] == "ID" and toks[j+1][0] == "." and \
                toks[j+2][0] == "ID" and toks[j+3][0] == "(":
            # struct method returning String: p.make()
            found, vty = self.lookup_var(t[1])
            info = self.methods.get((vty, toks[j+2][1])) \
                if found and vty else None
            if not info or (info.get("ret") or (None,))[0] != \
                    "string":
                return False
            j = self._skip_parens(j + 3)
        elif t[0] == "(":
            # parenthesised string value: (s) / ("x") / (f());
            # (s.len()) / (s == t) are scalar shapes.
            if not self._str_ahead_at(j + 1):
                return False
            close = self._skip_parens(j)
            depth = 0
            for k in range(j + 1, close - 1):
                if toks[k][0] == "(":
                    depth += 1
                elif toks[k][0] == ")":
                    depth -= 1
                elif depth == 0 and toks[k][0] in ("==", "!="):
                    return False
                elif depth == 0 and toks[k][0] == "." and \
                        toks[k+1][0] == "ID" and \
                        toks[k+1][1] in ("len", "is_empty",
                                          "bytes", "as_bytes",
                                          "push", "push_str",
                                          "clear"):
                    return False
            j = close
        else:
            return False
        while toks[j][0] == "." and toks[j+1][0] == "ID" and \
                toks[j+1][1] in ("to_string", "to_owned",
                                 "clone") and \
                toks[j+2][0] == "(" and toks[j+3][0] == ")":
            j += 4
        return toks[j][0] in terms

    def _skip_parens(self, j):
        depth = 0
        while j < len(self.toks):
            if self.toks[j][0] == "(":
                depth += 1
            elif self.toks[j][0] == ")":
                depth -= 1
                if depth == 0:
                    return j + 1
            j += 1
        return j

    def trap_lines(self, cond_text):
        trap = self.fresh()
        return [f"if {cond_text} {{",
                f" let {trap} = 1 / 0", "}"]

    def select_byte(self, pre, base, idx_var):
        """Byte at variable index (caller bounds-checks): if-chain
        select over the 32 byte slots, default 0."""
        res = self.fresh()
        pre.append(f"let mut {res} = 0")
        for i in range(STR_CAP):
            pre.append(f"if {idx_var} == {i} {{")
            pre.append(f" {res} = {base}_{i + 1} + 0")
            pre.append("}")
        return res

    def store_byte_at(self, pre, base, pos_var, val_text):
        for i in range(STR_CAP):
            pre.append(f"if {pos_var} == {i} {{")
            pre.append(f" {base}_{i + 1} = ({val_text}) + 0")
            pre.append("}")

    def append_string(self, pre, dst, src, line):
        """dst.push_str(src): cap trap before any mutation, then a
        runtime copy loop (select+store if-chains inside)."""
        total = self.fresh()
        pre.append(f"let {total} = {dst}_0 + {src}_0")
        pre += self.trap_lines(f"{total} > {STR_CAP}")
        idx = self.fresh()
        pre.append(f"let mut {idx} = 0")
        pre.append(f"while {idx} < {src}_0 {{")
        inner = []
        bv = self.select_byte(inner, src, idx)
        pos = self.fresh()
        inner.append(f"let {pos} = {dst}_0 + {idx}")
        self.store_byte_at(inner, dst, pos, bv)
        inner.append(f"{idx} += 1")
        pre += [" " + l for l in inner]
        pre.append("}")
        pre.append(f"{dst}_0 = {total} + 0")

    def push_char(self, pre, base, cp_text, line):
        """base.push(char): UTF-8 encode (const or runtime cp),
        cap trap before mutation, never truncation."""
        if re.fullmatch(r"\d+", cp_text.strip()):
            cp = int(cp_text.strip())
            if cp > 0x10FFFF or 0xD800 <= cp <= 0xDFFF:
                raise Rt2Sa3Error("BadCharLiteral", line,
                                  f"push U+{cp:X}")
            data = chr(cp).encode("utf-8")
            total = self.fresh()
            pre.append(f"let {total} = {base}_0 + {len(data)}")
            pre += self.trap_lines(f"{total} > {STR_CAP}")
            for k, b in enumerate(data):
                pos = self.fresh()
                pre.append(f"let {pos} = {base}_0 + {k}")
                self.store_byte_at(pre, base, pos, str(b))
            pre.append(f"{base}_0 = {total} + 0")
            return
        cp = cp_text.strip()
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", cp):
            tmp = self.fresh()
            pre.append(f"let {tmp} = {cp}")
            cp = tmp
        pre += self.trap_lines(f"{cp} < 0")
        pre += self.trap_lines(
            f"({cp} >= 55296) & ({cp} < 57344)")
        n = self.fresh()
        bs = [self.fresh() for _ in range(4)]
        pre.append(f"let mut {n} = 0")
        for b in bs:
            pre.append(f"let mut {b} = 0")
        ranges = [
            (f"{cp} < 128", 1, [f"{cp}"]),
            (f"({cp} >= 128) & ({cp} < 2048)", 2,
             [f"192 + ({cp} >> 6)", f"128 + ({cp} & 63)"]),
            (f"({cp} >= 2048) & ({cp} < 65536)", 3,
             [f"224 + ({cp} >> 12)",
              f"128 + (({cp} >> 6) & 63)", f"128 + ({cp} & 63)"]),
            (f"({cp} >= 65536) & ({cp} < 1114112)", 4,
             [f"240 + ({cp} >> 18)",
              f"128 + (({cp} >> 12) & 63)",
              f"128 + (({cp} >> 6) & 63)", f"128 + ({cp} & 63)"]),
        ]
        for cond, cnt, vals in ranges:
            pre.append(f"if {cond} {{")
            pre.append(f" {n} = {cnt}")
            for b, v in zip(bs, vals):
                pre.append(f" {b} = {v}")
            pre.append("}")
        pre += self.trap_lines(f"{n} == 0")
        total = self.fresh()
        pre.append(f"let {total} = {base}_0 + {n}")
        pre += self.trap_lines(f"{total} > {STR_CAP}")
        for k, b in enumerate(bs):
            pre.append(f"if {k} < {n} {{")
            inner = []
            pos = self.fresh()
            inner.append(f"let {pos} = {base}_0 + {k}")
            self.store_byte_at(inner, base, pos, b)
            pre += [" " + l for l in inner]
            pre.append("}")
        pre.append(f"{base}_0 = {total} + 0")

    def string_eq(self, pre, a, b):
        """Equality temp: same len and every in-range byte equal.
        Stale bytes past len are ignored."""
        terms = [f"({a}_0 == {b}_0)"]
        for i in range(1, STR_SLOTS):
            terms.append(
                f"((({i - 1} < {a}_0) == 0) | ({a}_{i} == {b}_{i}))")
        res = self.fresh()
        pre.append(f"let {res} = " + " & ".join(terms))
        return res

    def payload_of_text(self, text):
        core = text.strip().strip("()")
        if core in self.payloads:
            return core, self.payloads[core][0]
        return None, None

    def ctor_ahead(self):
        """At a payload constructor / unit variant of a payload
        enum or Option/Result? Returns (ename, variant) or None.
        Only consulted in payload contexts (let/assign/arg/match
        scrutinee/return), where a unit variant means the payload
        value, not its tag."""
        t = self.peek()
        if t[0] != "ID":
            return None
        if self.peek(1)[0] == "::" and self.peek(2)[0] == "ID":
            ename, var = t[1], self.peek(2)[1]
            if self.is_payload_enum(ename) and \
                    self.variant_info(ename, var) is not None and \
                    self.lookup_local(ename) is None:
                return ename, var
            return None
        var = t[1]
        if self.lookup_local(var) is not None:
            return None
        for ename in ("Option", "Result"):
            if ename in self.builtins and var in self.builtins[ename]:
                return ename, var
        if var in self.variant_of:
            ename = self.variant_of[var][0]
            if ename in self.payload_enums:
                return ename, var
        return None

    def parse_payload_ctor(self, pre, force_ename=None):
        """Parse constructor at cursor; return (ename, slot texts)
        with tag first, zero-padded to the enum slot count.
        force_ename (batch8 fam-fs): an Ok/Err ctor read in an
        io::Result context is the IoResult builtin, not plain
        Result -- same tags/layout, distinct type."""
        ename, var = self.ctor_ahead()
        if force_ename is not None:
            if ename != "Result" or var not in ("Ok", "Err"):
                raise Rt2Sa3Error(
                    "PayloadTypeMismatch", self.peek()[2],
                    f"{ename}::{var} vs std::io::Result")
            ename = force_ename
        line = self.peek()[2]
        tag, arity, fields = self.variant_info(ename, var)
        self.next()
        if self.peek()[0] == "::":
            self.next(); self.next()
        elems = []
        if fields is not None:
            if self.peek()[0] != "{":
                raise Rt2Sa3Error("EnumVariantFormUnsupported", line,
                                  f"{ename}::{var} needs {{..}}")
            self.next()
            given = {}
            while self.peek()[0] != "}":
                f = self.expect("ID")
                if f[1] not in fields:
                    raise Rt2Sa3Error("StructUnknownField", f[2],
                                      f"{ename}::{var}.{f[1]}")
                if f[1] in given:
                    raise Rt2Sa3Error("StructLiteralDuplicateField",
                                      f[2], f[1])
                if self.accept(":"):
                    self.check_container_borrow(f[2], ename)
                    v = self.expr(pre)
                else:
                    self.check_for_scope(f[1], f[2])
                    v = self.lookup_local(f[1]) or f[1]
                    if v in self.refs:
                        raise Rt2Sa3Error(
                            "BorrowContainerUnsupported", f[2],
                            f"{ename}.{f[1]}: reference "
                            "stored in a payload")
                if self.float_of(v) is not None or \
                        self.ty_of(v) is not None or \
                        self.agg_kind_of_text(v) is not None:
                    raise Rt2Sa3Error("EnumPayloadTypeUnsupported",
                                      f[2], f[1])
                given[f[1]] = v
                if not self.accept(","): break
            self.expect("}")
            missing = [f for f in fields if f not in given]
            if missing:
                raise Rt2Sa3Error("StructMissingField", line,
                                  f"{ename}::{var} missing "
                                  f"{', '.join(missing)}")
            elems = [given[f] for f in fields]
        elif arity:
            if self.peek()[0] != "(":
                raise Rt2Sa3Error("EnumVariantFormUnsupported", line,
                                  f"{ename}::{var} needs (...)")
            self.next()
            if self.peek()[0] != ")":
                while True:
                    self.check_container_borrow(line, ename)
                    e = self.expr(pre)
                    if self.float_of(e) is not None or \
                            self.ty_of(e) is not None or \
                            self.agg_kind_of_text(e) is not None:
                        raise Rt2Sa3Error(
                            "EnumPayloadTypeUnsupported", line, e)
                    elems.append(e)
                    if not self.accept(","): break
                    if self.peek()[0] == ")": break
            self.expect(")")
            if len(elems) != arity:
                raise Rt2Sa3Error("EnumPayloadArity", line,
                                  f"{ename}::{var} wants {arity} "
                                  f"payload values, got {len(elems)}")
        else:
            if self.peek()[0] in ("(", "{"):
                raise Rt2Sa3Error("EnumVariantFormUnsupported", line,
                                  f"{ename}::{var} is a unit variant")
        slots = [str(tag)] + elems
        slots += ["0"] * (self.payload_slots(ename) - len(slots))
        return ename, slots

    def payload_value_elems(self, pre, want_ename, line, what):
        """Parse a payload value (ctor / unit / payload var copy /
        aggregate-returning call, batch5) at the cursor in a
        payload context; return slot texts. want_ename None =
        infer. A trailing `?` here is a type error: `?` yields
        the scalar payload, not the Option/Result itself."""
        ename, slots = self._payload_value_inner(pre, want_ename,
                                                 line, what)
        if self.peek()[0] == "?":
            raise Rt2Sa3Error(
                "TryTypeMismatch", self.peek()[2],
                f"{what}: `?` yields the {ename} payload value, "
                f"not {ename} itself")
        return ename, slots

    def _payload_value_inner(self, pre, want_ename, line, what):
        ahead = self.agg_call_ahead()
        if ahead is not None and \
                self.toks[ahead[1]][0] in (",", ")", ";", "}", "{"):
            _kind, slots = self.agg_value_elems(
                pre, ("payload", want_ename) if want_ename else None,
                line, what)
            return _kind[1], slots
        if self.peek()[0] == "(":
            # parenthesised payload value: (f()) / (Some(1)) / (o)
            self.next()
            ename, slots = self._payload_value_inner(
                pre, want_ename, line, what)
            self.expect(")")
            return ename, slots
        if self.nested_elem_ahead():
            _b, _k = self.lookup_nested_var(self.peek()[1])
            if _k == "vecopt":
                if want_ename is not None and \
                        want_ename != "Option":
                    raise Rt2Sa3Error(
                        "PayloadTypeMismatch", line,
                        f"{what}: Option vs {want_ename}")
                _kind, slots = self.agg_value_elems(
                    pre, ("payload", "Option"), line, what)
                return "Option", slots
        if self.pop_ahead():
            # v.pop() is an Option<i64> payload value (batch5)
            if "Option" not in self.builtins:
                raise Rt2Sa3Error("VecMethodUnsupported",
                                  self.peek()[2],
                                  "pop: Option builtin shadowed")
            if want_ename is not None and want_ename != "Option":
                raise Rt2Sa3Error("PayloadTypeMismatch", line,
                                  f"{what}: Option vs {want_ename}")
            return "Option", self.vec_pop_slots(pre)
        if self.cont_option_ahead():
            # m.get/insert/remove is Option<i64> (batch6)
            if "Option" not in self.builtins:
                raise Rt2Sa3Error("HashMapMethodUnsupported",
                                  self.peek()[2],
                                  "Option builtin shadowed")
            if want_ename is not None and want_ename != "Option":
                raise Rt2Sa3Error("PayloadTypeMismatch", line,
                                  f"{what}: Option vs {want_ename}")
            return "Option", self.cont_option_slots(pre)
        if self.ctor_ahead() is not None and \
                not self._ctor_chain_ahead():
            ename, slots = self.parse_payload_ctor(
                pre, force_ename="IoResult"
                if want_ename == "IoResult" else None)
            if want_ename is not None and ename != want_ename:
                raise Rt2Sa3Error("PayloadTypeMismatch", line,
                                  f"{what}: {ename} vs {want_ename}")
            return ename, slots
        if self.payload_call_ahead() is not None and \
                not self._call_chain_ahead():
            ename, slots = self.parse_payload_call(pre)
            if want_ename is not None and ename != want_ename:
                raise Rt2Sa3Error("PayloadTypeMismatch", line,
                                  f"{what}: {ename} vs {want_ename}")
            return ename, slots
        t = self.peek()
        if t[0] == "ID":
            base, ename, n = self.lookup_payload_var(t[1])
            if base is not None and \
                    self.peek(1)[0] in (",", ")", ";", "}", "{"):
                self.next()
                if want_ename is not None and ename != want_ename:
                    raise Rt2Sa3Error("PayloadTypeMismatch", line,
                                      f"{what}: {ename} vs "
                                      f"{want_ename}")
                if self.closure_stack and \
                        self.scope_index(t[1]) < \
                        self.closure_stack[-1]["scope_depth"]:
                    raise Rt2Sa3Error(
                        "ClosureCaptureUnsupported", t[2],
                        f"{t[1]}: payload capture not modelled")
                return ename, [f"{base}_{i}" for i in range(n)]
        # batch7: method-form payload temp (try_reserve/map/
        # copied/cloned/try_into) materialised by atom postfix
        self.agg_expr_depth += 1
        try:
            e = self.expr(pre)
        finally:
            self.agg_expr_depth -= 1
        base, ename = self.payload_of_text(e)
        if base is not None:
            if want_ename is not None and ename != want_ename:
                raise Rt2Sa3Error("PayloadTypeMismatch", line,
                                  f"{what}: {ename} vs "
                                  f"{want_ename}")
            n = self.payloads[base][1]
            return ename, [f"{base}_{i}" for i in range(n)]
        raise Rt2Sa3Error("PayloadValueUnsupported", t[2],
                          f"{what}: expected "
                          f"{want_ename or 'payload'} constructor, "
                          "variable or Option/Result-returning call")

    # ---------- batch5 fam-try: `?` propagation, merged onto
    # the fam-ret return ABI below (slot0/tag in the return
    # word, slots[1:] through the hidden trailing out ptr;
    # caller stack_allocs the buffer per call). No second
    # out-ptr-first shape: payload_call_lines / payload_ret_lines
    # are thin adapters over emit_call / agg_return_lines.
    def ret_payload_at(self, close_idx):
        """Return-type scan: tokens after the param list close
        paren; "Option"/"Result" or None. Registries derive the
        same fact from the fam-ret kind; kept as the direct
        token-level classifier."""
        toks = self.toks
        if close_idx + 2 < len(toks) and \
                toks[close_idx + 1][0] == "->" and \
                toks[close_idx + 2][0] == "ID" and \
                toks[close_idx + 2][1] in self.builtins:
            return toks[close_idx + 2][1]
        return None

    def payload_call_lines(self, pre, mangled, ename, hoisted,
                           writebacks=None):
        """Caller side via the fam-ret ABI: emit_call stack_allocs
        the slots[1:] buffer, appends it as hidden trailing arg,
        slot0 is the call's return word. Returns slot texts."""
        return self.emit_call(pre, mangled, hoisted,
                              ("payload", ename), writebacks)

    def bind_payload_slots(self, pre, ename, slots):
        """Bind slot texts to a fresh flattened payload base so
        `?` / method postfix can read base_0/base_1."""
        base = self.fresh().replace("__rt_t", "__rt_u")
        self.payloads[base] = (ename, self.payload_slots(ename))
        for i, v in enumerate(slots):
            pre.append(f"let {base}_{i} = ({v}) + 0")
        return base

    def payload_ret_lines(self, pad, pre, slots):
        """Callee side via the fam-ret ABI: agg_return_lines
        stores slots[1:] through the out ptr, returns slot0."""
        return self.agg_return_lines(pad, pre, slots,
                                     self.current_ret_ctx())

    def try_lower(self, pre, ename, slots, line):
        """`operand?` where operand is Option/Result slots.
        Wrong tag early-returns None / Err(e) from the enclosing
        fn through its out pointer; right tag yields the payload
        slot as a scalar expr text."""
        if self.cur_ret is None:
            raise Rt2Sa3Error(
                "TryUnsupported", line,
                "`?` only inside a fn returning Option/Result")
        if ename not in self.builtins or ename != self.cur_ret:
            raise Rt2Sa3Error(
                "TryTypeMismatch", line,
                f"`?` on {ename} inside a fn returning "
                f"{self.cur_ret}")
        good_var = "Some" if ename == "Option" else "Ok"
        bad_var = "None" if ename == "Option" else "Err"
        good = self.variant_info(ename, good_var)[0]
        bad = self.variant_info(ename, bad_var)[0]
        tag, val = slots[0], slots[1]
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|-?\d+", tag):
            tmp = self.fresh()
            pre.append(f"let {tmp} = ({tag}) + 0")
            tag = tmp
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|-?\d+", val):
            tmp = self.fresh()
            pre.append(f"let {tmp} = ({val}) + 0")
            val = tmp
        pre.append(f"if {tag} != {good} {{")
        # fam-ret ABI: tag travels in the return word, only the
        # payload slot goes through the out ptr (at +0). Err(e)
        # propagates the error slot; None zeroes it so a stale
        # payload never leaks into the caller's buffer.
        pre.append(f" store {self.cur_out}+0, "
                   f"{val if ename in ('Result', 'IoResult') else 0} as i64")
        pre.append(f" return {bad}")
        pre.append("}")
        return f"({val} + 0)"

    def payload_call_ahead(self):
        """At an Option/Result-returning call? Returns its
        "Option"/"Result" or None. Forms: free fn f(..), generic
        g(..)/g::<..>(..), assoc P::m(..), method p.m(..).
        Derived from the fam-ret kind registries (fn_ret /
        info["ret"]); custom payload-enum returns are aggregate
        values but not `?`-able builtins, so they return None
        here and travel the agg_call_ahead path instead."""
        def builtin(kind):
            return kind[1] if kind is not None and \
                kind[0] == "payload" and \
                kind[1] in self.builtins else None
        t = self.peek()
        if t[0] != "ID":
            return None
        name = t[1]
        if self.peek(1)[0] == "(" and \
                self.lookup_local(name) is None:
            kind = self.fn_ret.get(name)
            if kind is None and name in self.generic_fns:
                kind = self.generic_fns[name].get("ret")
            return builtin(kind)
        if self.peek(1)[0] == "::" and self.peek(2)[0] == "<":
            info = self.generic_fns.get(name)
            if info and self.lookup_local(name) is None:
                return builtin(info.get("ret"))
            return None
        if self.peek(1)[0] == "::" and self.peek(2)[0] == "ID" \
                and self.peek(3)[0] == "(" and \
                self.lookup_local(name) is None:
            if name in self.structs:
                info = self.methods.get((name, self.peek(2)[1]))
                return builtin(info.get("ret")) if info else None
            if name == "Self" and self.self_info is not None:
                info = self.methods.get(
                    (self.self_info[0], self.peek(2)[1]))
                return builtin(info.get("ret")) if info else None
            if name in self.traits:
                # Trait::m(recv, ...): receiver var/self picks impl
                recv = self.peek(4)
                if recv[0] != "ID":
                    return None
                if recv[1] == "self" and self.self_info is not None:
                    ty = self.self_info[0]
                else:
                    _found, ty = self.lookup_var(recv[1])
                impl = self.trait_impls.get((name, ty)) \
                    if ty is not None else None
                info = impl["methods"].get(self.peek(2)[1]) \
                    if impl else None
                return builtin(info.get("ret")) if info else None
            return None
        if self.peek(1)[0] == "." and self.peek(2)[0] == "ID" \
                and self.peek(3)[0] == "(":
            if name == "self" and self.self_info is not None:
                vty = self.self_info[0]
            else:
                _found, vty = self.lookup_var(name)
            if vty is not None:
                info = self.methods.get((vty, self.peek(2)[1]))
                return builtin(info.get("ret")) if info else None
        return None

    def parse_payload_call(self, pre):
        """Parse an Option/Result-returning call at the cursor
        (payload_call_ahead() is not None); return (ename, slot
        texts) via the caller out-ptr shape."""
        t = self.peek()
        if self.peek(1)[0] == ".":
            # p.m(..): reuse method_call, which binds slots to a
            # payload base when the method returns Option/Result
            recv = self.next()
            self.next()  # .
            f = self.next()
            emitted = "__rt_self" if recv[1] == "self" and \
                self.self_info is not None else \
                self.lookup_local(recv[1]) or recv[1]
            base = self.method_call(pre, emitted, f)
            ename, n = self.payloads[base]
            return ename, [f"{base}_{i}" for i in range(n)]
        self.next()  # callee name; helpers expect it consumed
        if self.peek()[0] == "::" and self.peek(1)[0] == "ID":
            if t[1] in self.traits:
                return self.trait_call(pre, t, want_payload=True)
            return self.assoc_call(pre, t, want_payload=True)
        if t[1] in self.generic_fns and t[1] not in self.fns:
            turbo = self.peek()[0] == "::"
            return self.generic_call(pre, t, turbofish=turbo,
                                     want_payload=True)
        return self.free_call(pre, t, want_payload=True)

    def _chain_meth_at(self, end):
        return self.toks[end][0] == "." and \
            self.toks[end + 1][0] == "ID" and \
            self.toks[end + 1][1] in (
                "map", "and_then", "map_err", "copied",
                "cloned") and self.toks[end + 2][0] == "("

    def _ctor_chain_ahead(self):
        i = self.i
        if self.toks[i + 1][0] == "::":
            i += 2
        i += 1
        if self.toks[i][0] in ("(", "{"):
            i = self._match_bracket(i) + 1
        return self._chain_meth_at(i)

    def _call_chain_ahead(self):
        ahead = self.agg_call_ahead()
        return ahead is not None and \
            self._chain_meth_at(ahead[1])

    def _payload_chain_end(self, end):
        """Walk .map/.and_then/.map_err/.copied/.cloned(..)
        chains (batch8 fam-fs: opened().and_then(..)
        .map_err(..) as a whole payload value); return the
        token index just past the chain."""
        while self.toks[end][0] == "." and \
                self.toks[end + 1][0] == "ID" and \
                self.toks[end + 1][1] in (
                    "map", "and_then", "map_err", "copied",
                    "cloned") and \
                self.toks[end + 2][0] == "(":
            end = self._match_bracket(end + 2) + 1
        return end

    def payload_value_start(self):
        """At a payload value (ctor / payload var / payload call)
        whose whole-value terminator is one of `terms`? Returns
        the terminator token kind or None. Token scan only; used
        to intercept let/return/tail/discard positions without
        stealing `o?`, `o.m()`, `f() + 1` etc."""
        if self.ctor_ahead() is not None:
            i = self.i
            if self.toks[i + 1][0] == "::":
                i += 2
            i += 1
            if self.toks[i][0] in ("(", "{"):
                i = self._match_bracket(i) + 1
            return self.toks[i][0]
        if self.pop_ahead():
            # v . pop ( ) <terminator>
            return self.toks[self.i + 5][0]
        if self.cont_option_ahead():
            # m . get/insert/remove ( args ) <terminator>
            return self.toks[self._match_bracket(self.i + 3) + 1][0]
        # batch7 method-form payloads: v.try_reserve(_exact)(..)
        # (Result), o.map(..)/o.copied()/o.cloned() (Option/
        # Result), x.try_into() (Result) as a whole payload value
        t0 = self.peek()
        if t0[0] == "ID" and self.peek(1)[0] == "." and \
                self.peek(2)[0] == "ID" and \
                self.peek(3)[0] == "(":
            meth = self.peek(2)[1]
            _b, akind, _n = self.lookup_agg(t0[1])
            emitted = self.lookup_local(t0[1])
            is_vec = emitted is not None and emitted in self.vecs
            is_payload = self.lookup_payload_var(t0[1])[0] \
                is not None
            found, ty = self.lookup_var(t0[1])
            is_scalar = found and ty is None and not is_payload \
                and akind is None and not is_vec and \
                emitted not in self.strings and \
                emitted not in self.conts
            if (meth in ("try_reserve", "try_reserve_exact")
                    and is_vec) or \
                    (meth in ("map", "copied", "cloned",
                              "and_then", "map_err")
                     and is_payload) or \
                    (meth == "try_into" and is_scalar):
                end = self._match_bracket(self.i + 3) + 1
                return self.toks[
                    self._payload_chain_end(end)][0]
        if self.payload_call_ahead() is not None:
            i = self.i
            # walk to the argument '(' (turbofish <..> may sit
            # between the name and the paren)
            while self.toks[i][0] != "(":
                if self.toks[i][0] == "<":
                    i = self._match_angle(i) + 1
                else:
                    i += 1
            end = self._match_bracket(i) + 1
            return self.toks[self._payload_chain_end(end)][0]
        t = self.peek()
        if t[0] == "ID" and self.lookup_payload_var(t[1])[0]:
            return self.peek(1)[0]
        if t[0] == "(":
            # (payload value) terminator: recurse inside by hand
            save = self.i
            self.i += 1
            inner = self.payload_value_start()
            self.i = save
            if inner == ")":
                return self.toks[self._match_bracket(save) + 1][0]
        return None

    def _match_bracket(self, i):
        depth = 0
        while i < len(self.toks):
            k = self.toks[i][0]
            if k in ("(", "[", "{"):
                depth += 1
            elif k in (")", "]", "}"):
                depth -= 1
                if depth == 0:
                    return i
            elif k == "EOF":
                break
            i += 1
        return i

    def _match_angle(self, i):
        depth = 0
        while i < len(self.toks):
            k = self.toks[i][0]
            if k == "<":
                depth += 1
            elif k == "<<":
                depth += 2
            elif k == ">":
                depth -= 1
                if depth == 0:
                    return i
            elif k == ">>":
                depth -= 2
                if depth <= 0:
                    return i
            elif k == "EOF":
                break
            i += 1
        return i

    # ---------- batch5 fam-ret: aggregate return flattening
    # Kind = ("struct", name) | ("payload", enum) |
    # ("tuple", n) | ("array", n) | ("string", kind) (fam-string,
    # 33 slots) | ("vec", "i64") (fam-vec, 17 slots) |
    # ("hashmap", "i64") | ("hashset", "i64") (fam-cont-a, 49
    # slots). A value is
    # n scalar slots; slot0 travels in
    # the SA return word, slots[1:] through a hidden out-ptr
    # buffer the caller stack_allocs per call. ONE return ABI
    # for every kind, string and Vec included.
    AGG_KINDS = ("struct", "payload", "tuple", "array", "string",
                 "vec", "slice") + tuple(CONT_PREFIX) + \
        NESTED_KINDS

    def agg_slot_count(self, kind):
        if kind[0] == "struct":
            return len(self.structs[kind[1]])
        if kind[0] == "payload":
            return self.payload_slots(kind[1])
        if kind[0] == "string":
            return STR_SLOTS
        if kind[0] in ("vec", "slice"):
            return VEC_SLOTS
        if kind[0] in CONT_PREFIX:
            return STD_SLOTS[kind[0]]
        if kind[0] in NESTED_KINDS:
            return NESTED_SLOTS[kind[0]]
        return kind[1]

    @staticmethod
    def agg_kind_name(kind):
        if kind is None:
            return "scalar"
        if kind[0] == "vec":
            return "Vec<scalar>"
        if kind[0] == "hashmap":
            return "HashMap<i64, i64>"
        if kind[0] == "hashset":
            return "HashSet<i64>"
        if kind[0] == "btreemap":
            return "BTreeMap<i64, i64>"
        if kind[0] == "btreestr":
            return "BTreeMap<String, i64>"
        if kind[0] == "vecdeque":
            return "VecDeque<scalar>"
        if kind[0] == "duration":
            return "Duration"
        if kind[0] == "path":
            return "&Path"
        if kind[0] == "pathbuf":
            return "PathBuf"
        if kind[0] == "slice":
            return "&[i64]"
        if kind[0] in NESTED_KINDS:
            return NESTED_NAME[kind[0]]
        if kind[0] in ("struct", "payload", "string"):
            return "std::io::Result" if kind[1] == "IoResult" \
                else kind[1]
        return f"{kind[0]} {kind[1]}"

    @staticmethod
    def agg_return_reject_name(kind):
        # fam-string vocabulary for a string value returned
        # from a scalar fn/closure; fam-ret vocabulary else
        if kind[0] == "string":
            return "StringTypeMismatch"
        if kind[0] == "vec":
            return "VecReturnUnsupported"
        if kind[0] in CONT_PREFIX:
            return CONT_PREFIX[kind[0]] + "ReturnUnsupported"
        if kind[0] == "slice":
            return "SliceReturnUnsupported"
        if kind[0] in NESTED_KINDS:
            return "NestedReturnUnsupported"
        return kind[0].capitalize() + "ReturnUnsupported"

    def check_agg_kind(self, want, got, line, what):
        if want is None or want == got:
            return
        if want == ("path", "i64") and got == ("pathbuf", "i64"):
            return  # &PathBuf -> &Path coercion, flat copy
        if want[0] == "string":
            if got[0] == "string":
                # &String -> &str coercion, flat copy here
                self.check_string_kind(want[1], got[1], line, what)
                return
            raise Rt2Sa3Error(
                "StringTypeMismatch", line,
                f"{what}: {self.agg_kind_name(got)} vs "
                f"{self.agg_kind_name(want)}")
        if want[0] == "vec":
            raise Rt2Sa3Error(
                "VecReturnUnsupported"
                if what in ("return", "tail")
                else "VecTypeMismatch", line,
                f"{what}: {self.agg_kind_name(got)} vs "
                "Vec<scalar>")
        if want[0] in CONT_PREFIX:
            raise Rt2Sa3Error(
                CONT_PREFIX[want[0]] + "ReturnUnsupported"
                if what in ("return", "tail")
                else CONT_PREFIX[want[0]] + "TypeMismatch", line,
                f"{what}: {self.agg_kind_name(got)} vs "
                f"{self.agg_kind_name(want)}")
        if want[0] == "slice":
            raise Rt2Sa3Error(
                "SliceTypeMismatch", line,
                f"{what}: {self.agg_kind_name(got)} vs &[i64]")
        if want[0] in NESTED_KINDS:
            raise Rt2Sa3Error(
                "NestedReturnUnsupported"
                if what in ("return", "tail")
                else "NestedTypeMismatch", line,
                f"{what}: {self.agg_kind_name(got)} vs "
                f"{self.agg_kind_name(want)}")
        name = {"struct": "StructTypeMismatch",
                "payload": "PayloadTypeMismatch"}.get(
                    want[0], "AggTypeMismatch")
        raise Rt2Sa3Error(name, line,
                          f"{what}: {self.agg_kind_name(got)} vs "
                          f"{self.agg_kind_name(want)}")

    def reject_agg_cond(self, cond, line):
        """Aggregate/string/struct value as a condition: keep
        each family's reject vocabulary."""
        if self.float_of(cond) is not None:
            raise Rt2Sa3Error("FloatCondUnsupported", line, cond)
        kind = self.agg_kind_of_text(cond)
        if kind is None:
            return
        name = {"string": "StringCondUnsupported",
                "struct": "StructCondUnsupported",
                "vec": "VecValueUnsupported",
                "hashmap": "HashMapValueUnsupported",
                "hashset": "HashSetValueUnsupported",
                "btreemap": "BTreeMapValueUnsupported",
                "btreestr": "BTreeMapValueUnsupported",
                "vecdeque": "VecDequeValueUnsupported",
                "duration": "DurationValueUnsupported",
                "path": "PathValueUnsupported",
                "pathbuf": "PathBufValueUnsupported",
                "btreemap": "BTreeMapValueUnsupported",
                "btreestr": "BTreeMapValueUnsupported",
                "vecdeque": "VecDequeValueUnsupported",
                "duration": "DurationValueUnsupported",
                "path": "PathValueUnsupported",
                "pathbuf": "PathBufValueUnsupported",
                "slice": "SliceValueUnsupported",
                "vecvec": "NestedValueUnsupported",
                "vecopt": "NestedValueUnsupported",
                "optvec": "NestedValueUnsupported"}.get(
                    kind[0], "AggCondUnsupported")
        raise Rt2Sa3Error(name, line, cond)

    def current_ret_ctx(self):
        return self.ret_ctx_stack[-1] if self.ret_ctx_stack else None

    def reject_agg_scalar(self, text, line, what):
        """Loud reject when an aggregate temp/var text lands in
        a scalar operand position."""
        if text.strip().strip("()") in self.refs:
            raise Rt2Sa3Error(
                "BorrowEscapeUnsupported", line,
                f"{what}: reference value in scalar context")
        kind = self.agg_kind_of_text(text)
        if kind is None:
            return
        name = {"struct": "StructValueInExprUnsupported",
                "payload": "PayloadValueUnsupported",
                "string": "StringTypeMismatch",
                "vec": "VecValueUnsupported",
                "hashmap": "HashMapValueUnsupported",
                "hashset": "HashSetValueUnsupported",
                "slice": "SliceValueUnsupported",
                "vecvec": "NestedValueUnsupported",
                "vecopt": "NestedValueUnsupported",
                "optvec": "NestedValueUnsupported"}.get(
                    kind[0], "AggValueUnsupported")
        raise Rt2Sa3Error(name, line,
                          f"{what}: {self.agg_kind_name(kind)} "
                          "value in scalar context")

    def out_param_name(self):
        name, k = "__rt_out", 1
        while name in self.all_ids:
            k += 1
            name = f"__rt_out_{k}"
        return name

    def agg_kind_of_text(self, text):
        core = text.strip().strip("()")
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", core):
            return None
        if core in self.temp_ty:
            return "struct", self.temp_ty[core]
        if core in self.payloads:
            return "payload", self.payloads[core][0]
        if core in self.tuples:
            return "tuple", self.tuples[core]
        if core in self.arrays:
            return "array", self.arrays[core]
        if core in self.strings:
            return "string", self.strings[core]
        if core in self.slices:
            return "slice", "i64"
        if core in self.conts:
            return self.conts[core], "i64"
        if core in self.vecs:
            return "vec", "i64"
        if core in self.nested:
            return self.nested[core], "i64"
        ty = self.lookup_var(core)[1]
        if ty is not None:
            return "struct", ty
        return None

    def agg_slots_of_text(self, pre, text, kind):
        core = text.strip().strip("()")
        if kind[0] == "struct":
            if core in self.temp_given:
                # drop the dead materialised literal when it is
                # the last pre line; slots are already temps
                if pre and pre[-1].startswith(
                        f"let {core} = {kind[1]} {{"):
                    pre.pop()
                return [self.temp_given[core][f]
                        for f, _ in self.structs[kind[1]]]
            slots = []
            for f, _ in self.structs[kind[1]]:
                tmp = self.fresh()
                pre.append(f"let {tmp} = {core}.{f}")
                slots.append(tmp)
            return slots
        return [f"{core}_{i}"
                for i in range(self.agg_slot_count(kind))]

    def materialize_agg(self, pre, kind, slots):
        """Bind aggregate slots to a fresh temp aggregate and
        return its base/temp name (postfix field/index/method
        reads then work through the ordinary atom paths)."""
        if kind[0] == "struct":
            vals = []
            for (f, _), v in zip(self.structs[kind[1]], slots):
                if not re.fullmatch(
                        r"[A-Za-z_][A-Za-z0-9_]*|-?\d+", v) or \
                        v in self.variant_of:
                    tmp = self.fresh()
                    pre.append(f"let {tmp} = {v}")
                    v = tmp
                vals.append(v)
            tmp = self.fresh()
            inner = ", ".join(
                f"{f}: {v}" for (f, _), v in
                zip(self.structs[kind[1]], vals))
            pre.append(f"let {tmp} = {kind[1]} {{ {inner} }}")
            self.temp_ty[tmp] = kind[1]
            self.temp_given[tmp] = {
                f: v for (f, _), v in zip(self.structs[kind[1]],
                                          vals)}
            return tmp
        base = self.fresh().replace("__rt_t", "__rt_u")
        if kind[0] == "payload":
            self.payloads[base] = (kind[1],
                                   self.payload_slots(kind[1]))
        elif kind[0] == "tuple":
            self.tuples[base] = kind[1]
        elif kind[0] == "string":
            self.strings[base] = kind[1]
            # string temps are mut String/str copies: push etc.
            # on a call result temp must be able to store slots
            self.agg_mut[base] = True
            for i, v in enumerate(slots):
                pre.append(f"let mut {base}_{i} = ({v}) + 0")
            return base
        elif kind[0] in ("vec", "slice"):
            self.vecs[base] = VEC_CAP
            if kind[0] == "slice":
                self.slices.add(base)
            # vec temps are mut copies: push/pop/index-write on
            # a call result temp must be able to store slots;
            # slice temps stay read-only via self.slices
            self.agg_mut[base] = True
            for i, v in enumerate(slots):
                pre.append(f"let mut {base}_{i} = ({v}) + 0")
            return base
        elif kind[0] in NESTED_KINDS:
            self.nested[base] = kind[0]
            self.agg_mut[base] = True
            for i, v in enumerate(slots):
                pre.append(f"let mut {base}_{i} = ({v}) + 0")
            return base
        elif kind[0] in CONT_PREFIX:
            self.conts[base] = kind[0]
            if kind[0] == "vecdeque":
                # layout registry only (iter chain / index
                # select reuse Vec slots); conts kind rules
                self.vecs[base] = VEC_CAP
            # cont temps are mut copies, like vec temps
            self.agg_mut[base] = True
            for i, v in enumerate(slots):
                pre.append(f"let mut {base}_{i} = ({v}) + 0")
            return base
        else:
            self.arrays[base] = kind[1]
        self.agg_mut[base] = False
        for i, v in enumerate(slots):
            pre.append(f"let {base}_{i} = ({v}) + 0")
        return base

    def emit_call(self, pre, mangled, args, ret_kind,
                  writebacks=None):
        """Emit a call; scalar -> result temp text, aggregate ->
        slot texts (slot0 = return word, slots[1:] loaded from
        a fresh caller buffer passed as hidden trailing arg).
        Borrow writebacks (&mut buffer loads / field reloads)
        run immediately after the call and its slot loads, so
        they land before any use of the result and on every
        path out of the call expression."""
        if ret_kind is None:
            tmp = self.fresh()
            pre.append(f"let {tmp} = call @{mangled}"
                       f"({', '.join(args)})")
            pre += writebacks or []
            return tmp
        n = self.agg_slot_count(ret_kind)
        call_args = list(args)
        buf = None
        if n > 1:
            buf = self.fresh()
            pre.append(f"let {buf} = stack_alloc {(n - 1) * 8}")
            call_args.append(buf)
        tmp = self.fresh()
        pre.append(f"let {tmp} = call @{mangled}"
                   f"({', '.join(call_args)})")
        slots = [tmp]
        for i in range(1, n):
            lt = self.fresh()
            pre.append(f"let {lt} = load {buf}+{(i - 1) * 8} "
                       f"as i64")
            slots.append(lt)
        pre += writebacks or []
        return slots

    def call_result_text(self, pre, mangled, args, ret_kind,
                         writebacks=None, float_width=None):
        r = self.emit_call(pre, mangled, args, ret_kind,
                           writebacks)
        if ret_kind is None:
            if float_width is not None:
                self.float_texts[r] = float_width
            return r
        return self.materialize_agg(pre, ret_kind, r)

    def _call_close_idx(self, open_idx):
        depth, j = 0, open_idx
        while j < len(self.toks):
            k = self.toks[j][0]
            if k == "(":
                depth += 1
            elif k == ")":
                depth -= 1
                if depth == 0:
                    return j
            elif k == "EOF":
                return None
            j += 1
        return None

    def agg_call_ahead(self, start=None):
        """At an aggregate-return call (free / generic / assoc /
        method-on-var-or-self / closure var, optionally chained
        through aggregate-return methods, optionally
        parenthesised)? Return (kind, end_index) where end_index
        is the token just past the call, else None."""
        i = self.i if start is None else start
        toks = self.toks

        def tok(j):
            return toks[min(j, len(toks) - 1)]

        t = tok(i)
        kind = end = None
        if t[0] == "(":
            inner = self.agg_call_ahead(i + 1)
            if inner is None or tok(inner[1])[0] != ")":
                return None
            kind, end = inner[0], inner[1] + 1
        elif t[0] == "ID":
            name = t[1]
            if tok(i + 1)[0] == "(":
                info = self.resolve_closure(name)
                if info is not None:
                    kind = info.get("ret")
                elif self.lookup_local(name) is not None:
                    return None
                elif name in self.generic_fns:
                    kind = self.generic_fns[name].get("ret")
                elif name in self.fn_ret:
                    kind = self.fn_ret[name]
                if kind is None:
                    return None
                close = self._call_close_idx(i + 1)
                if close is None:
                    return None
                end = close + 1
            elif tok(i + 1)[0] == "::" and tok(i + 2)[0] == "ID" \
                    and tok(i + 3)[0] == "(":
                if name in self.traits:
                    # Trait::m(recv, ...): receiver var/self
                    # picks the impl whose ret kind counts
                    recv = tok(i + 4)
                    if recv[0] != "ID":
                        return None
                    if recv[1] == "self" and \
                            self.self_info is not None:
                        ty = self.self_info[0]
                    else:
                        ty = self.lookup_var(recv[1])[1]
                    impl = self.trait_impls.get((name, ty)) \
                        if ty is not None else None
                    info = impl["methods"].get(tok(i + 2)[1]) \
                        if impl else None
                elif name == "Self" and self.self_info is not None:
                    info = self.methods.get(
                        (self.self_info[0], tok(i + 2)[1]))
                else:
                    info = self.methods.get((name, tok(i + 2)[1]))
                if info is None or info.get("ret") is None:
                    return None
                kind = info["ret"]
                close = self._call_close_idx(i + 3)
                if close is None:
                    return None
                end = close + 1
            elif tok(i + 1)[0] == "::" and tok(i + 2)[0] == "<" \
                    and name in self.generic_fns and \
                    self.lookup_local(name) is None:
                kind = self.generic_fns[name].get("ret")
                if kind is None:
                    return None
                depth, j = 0, i + 2
                while j < len(toks):
                    k = toks[j][0]
                    if k == "<":
                        depth += 1
                    elif k == "<<":
                        depth += 2
                    elif k == ">":
                        depth -= 1
                    elif k == ">>":
                        depth -= 2
                    elif k == "EOF":
                        return None
                    j += 1
                    if depth == 0:
                        break
                if tok(j)[0] != "(":
                    return None
                close = self._call_close_idx(j)
                if close is None:
                    return None
                end = close + 1
            elif tok(i + 1)[0] == "." and tok(i + 2)[0] == "ID" \
                    and tok(i + 3)[0] == "(":
                if name == "self" and self.self_info is not None:
                    sname = self.self_info[0]
                else:
                    sname = self.lookup_var(name)[1]
                if sname is None:
                    return None
                info = self.methods.get((sname, tok(i + 2)[1]))
                if info is None or info.get("ret") is None \
                        or info["self_kind"] is None:
                    return None
                kind = info["ret"]
                close = self._call_close_idx(i + 3)
                if close is None:
                    return None
                end = close + 1
            else:
                return None
        else:
            return None
        # chain: aggregate result . agg-return method(...)
        while tok(end)[0] == "." and tok(end + 1)[0] == "ID" \
                and tok(end + 2)[0] == "(" and kind[0] == "struct":
            info = self.methods.get((kind[1], tok(end + 1)[1]))
            if info is None or info.get("ret") is None \
                    or info["self_kind"] is None:
                break
            close = self._call_close_idx(end + 2)
            if close is None:
                break
            kind, end = info["ret"], close + 1
        return kind, end

    def agg_form_ahead(self, want=None):
        """At an aggregate value form (call/literal/ctor/var/
        self/string form, optionally parenthesised)? String
        forms only claim the position when a string (or an
        inferred kind) is wanted, so a string literal in a
        struct tail still rejects with string vocabulary."""
        if want is not None and want[0] == "string":
            # precise string shape only: `s.push_str(x);` /
            # `s.len()` statements in a string fn are NOT a
            # string tail value and must fall through to the
            # ordinary statement/discard paths
            if self.string_let_ahead(
                    terms=(";", "}", ",", ")", "+")):
                return True
            ahead = self.agg_call_ahead()
            if ahead is None or ahead[0][0] != "string":
                return False
            end = ahead[1]
            if self.toks[end][0] in (";", "}", ",", ")", "+"):
                return True
            return self.toks[end][0] == "." and \
                self.toks[end + 1][0] == "ID" and \
                self.toks[end + 1][1] in ("to_string",
                                          "to_owned", "clone")
        if want is not None and want[0] in NESTED_KINDS and \
                self.nested_value_ahead(want):
            return True
        if want is not None and want[0] == "vec" and \
                self.vec_value_ahead():
            return True
        if want is not None and want[0] in CONT_PREFIX and \
                self.cont_value_ahead(want[0]):
            return True
        if want is not None and want[0] == "payload" and \
                self.cont_option_ahead():
            end = self._match_bracket(self.i + 3) + 1
            return self.toks[end][0] in (";", "}", ",", ")")
        if want is not None and want[0] == "slice" and \
                self.slice_value_ahead():
            return True
        if self.agg_call_ahead() is not None:
            return True
        if want is None and self.string_let_ahead(
                terms=(";", "}", ",", ")", "+")):
            return True
        if self.peek()[0] == "(":
            save = self.i
            self.i += 1
            try:
                return self.agg_form_ahead(want)
            finally:
                self.i = save
        if self.at_struct_literal() or self.ctor_ahead() is not None:
            return True
        if self.peek()[0] in ("(", "[") and self.agg_literal_ahead():
            return True
        t = self.peek()
        if t[0] == "ID" and self.peek(1)[0] in (";", "}"):
            if t[1] == "self" and self.self_info is not None:
                return True
            if self.lookup_payload_var(t[1])[0] is not None:
                return True
            if self.lookup_var(t[1])[1] is not None:
                return True
            if self.lookup_agg(t[1])[1] is not None:
                return True
        return False

    def agg_value_elems(self, pre, want, line, what):
        """Parse one aggregate value at the cursor in an
        aggregate context; return (kind, slot texts). want None
        = infer (call / literal / ctor / var forms only)."""
        if want is not None and want[0] == "payload" and \
                self.payload_value_start() == "?":
            # let o: Option<..> = f()? / return f()? -- `?`
            # yields the scalar payload, not the aggregate
            raise Rt2Sa3Error(
                "TryTypeMismatch", self.peek()[2],
                f"{what}: `?` yields the {want[1]} payload "
                f"value, not {want[1]} itself")
        t = self.peek()
        if t[0] == "(" and not self.agg_literal_ahead():
            self.next()
            kind, slots = self.agg_value_elems(pre, want, line, what)
            self.expect(")")
            return kind, slots
        if self.agg_call_ahead() is not None:
            self.agg_expr_depth += 1
            try:
                e = self.expr(pre)
            finally:
                self.agg_expr_depth -= 1
            kind = self.agg_kind_of_text(e)
            if kind is None:
                raise Rt2Sa3Error("AggValueUnsupported", line, what)
            self.check_agg_kind(want, kind, line, what)
            return kind, self.agg_slots_of_text(pre, e, kind)
        if (want is not None and want[0] in NESTED_KINDS or
                self.nested_value_ahead(want)) and \
                not self.at_kw("if") and \
                not self.at_kw("match") and \
                not self.at_kw("loop"):
            kind0, slots = self.nested_value_slots(
                pre, want, line, what)
            kind = (kind0, "i64")
            self.check_agg_kind(want, kind, line, what)
            return kind, slots
        if self.nested_elem_ahead() and (
                want is None or want[0] in ("vec", "payload")):
            self.agg_expr_depth += 1
            try:
                e = self.expr(pre)
            finally:
                self.agg_expr_depth -= 1
            kind = self.agg_kind_of_text(e)
            if kind is None:
                raise Rt2Sa3Error(
                    "NestedValueUnsupported", line, what)
            self.check_agg_kind(want, kind, line, what)
            return kind, self.agg_slots_of_text(pre, e, kind)
        if self.slice_value_ahead() or (
                want is not None and want[0] == "slice" and
                not self.at_kw("if") and not self.at_kw("match")
                and not self.at_kw("loop") and
                self.agg_call_ahead() is None and
                not self.vec_value_ahead()):
            if want is not None and want[0] != "slice":
                self.check_agg_kind(want, ("slice", "i64"),
                                    line, what)
            slots = self.slice_value_slots(pre, line, what)
            return ("slice", "i64"), slots
        if self.vec_value_ahead():
            slots = self.vec_value_slots(pre, line, what)
            kind = ("vec", "i64")
            self.check_agg_kind(want, kind, line, what)
            return kind, slots
        if self.pop_ahead():
            # v.pop() in an aggregate context is Option<i64>
            if "Option" not in self.builtins:
                raise Rt2Sa3Error("VecMethodUnsupported",
                                  self.peek()[2],
                                  "pop: Option builtin shadowed")
            slots = self.vec_pop_slots(pre)
            kind = ("payload", "Option")
            self.check_agg_kind(want, kind, line, what)
            return kind, slots
        if self.cont_value_ahead():
            kind, slots = self.cont_value_slots(
                pre, line, what,
                want=want[0] if want is not None and
                want[0] in CONT_PREFIX else None)
            self.check_agg_kind(want, kind, line, what)
            return kind, slots
        if self.cont_option_ahead():
            # m.get/insert/remove in an aggregate context is
            # Option<i64> (batch6 fam-cont-a)
            if "Option" not in self.builtins:
                raise Rt2Sa3Error("HashMapMethodUnsupported",
                                  self.peek()[2],
                                  "Option builtin shadowed")
            slots = self.cont_option_slots(pre)
            kind = ("payload", "Option")
            self.check_agg_kind(want, kind, line, what)
            return kind, slots
        if self.at_struct_literal():
            sname, _lit, given = self.parse_struct_literal(pre)
            kind = ("struct", sname)
            self.check_agg_kind(want, kind, line, what)
            return kind, [given[f] for f, _ in self.structs[sname]]
        if self.ctor_ahead() is not None:
            ename, slots = self.parse_payload_ctor(
                pre, force_ename="IoResult"
                if want == ("payload", "IoResult") else None)
            kind = ("payload", ename)
            self.check_agg_kind(want, kind, line, what)
            return kind, slots
        if t[0] in ("(", "[") and self.agg_literal_ahead():
            akind = "tuple" if t[0] == "(" else "array"
            elems = self.agg_elems(pre, akind, line)
            kind = (akind, len(elems))
            self.check_agg_kind(want, kind, line, what)
            return kind, elems
        if t[0] == "ID" and t[1] == "self" and \
                self.self_info is not None and \
                self.peek(1)[0] in (",", ")", ";", "}", "{"):
            self.next()
            sname, _sk, fields = self.self_info
            kind = ("struct", sname)
            self.check_agg_kind(want, kind, line, what)
            return kind, [fields[f] for f, _ in self.structs[sname]]
        if t[0] == "ID":
            base, ename, n = self.lookup_payload_var(t[1])
            if base is not None and \
                    self.peek(1)[0] in (",", ")", ";", "}", "{"):
                if self.closure_stack and \
                        self.scope_index(t[1]) < \
                        self.closure_stack[-1]["scope_depth"]:
                    raise Rt2Sa3Error(
                        "ClosureCaptureUnsupported", t[2],
                        f"{t[1]}: payload capture not modelled")
                self.next()
                kind = ("payload", ename)
                self.check_agg_kind(want, kind, line, what)
                return kind, [f"{base}_{i}" for i in range(n)]
        if want is not None and self.at_kw("if"):
            return self.agg_if_value(pre, want, line, what)
        if want is not None and self.at_kw("match"):
            lines, slots, arms = self.parse_match(0, agg_kind=want)
            self.check_match_value(arms)
            pre += lines
            return want, slots
        if want is not None and self.at_kw("loop"):
            lines, slots, _ctx = self.loop_lines(
                0, demand_value=True, agg_kind=want)
            pre += lines
            return want, slots
        # batch6: *r / r struct copy through a reference
        _rn = None
        if t[0] == "*" and self.peek(1)[0] == "ID":
            _rn = self.peek(1)
        elif t[0] == "ID" and self.peek(1)[0] in \
                (",", ")", ";", "}", "{"):
            _rn = t
        if _rn is not None:
            _m, _info = self.lookup_ref(_rn[1])
            if _info is not None and _info["kind"] in (
                    "refstruct", "refmutstruct"):
                if t[0] == "*":
                    self.next()
                self.next()
                self.ref_usable(_rn[1], _m, _info, _rn[2])
                kind = ("struct", _info["sname"])
                self.check_agg_kind(want, kind, line, what)
                return kind, self.struct_fields_read(
                    pre, _info["target"], _info["sname"])
        # fallback expression: aggregate temp/var (materialised
        # call chain the ahead-scan missed, struct var copy...)
        # or a scalar, which is a loud mismatch here.
        self.agg_expr_depth += 1
        try:
            e = self.expr(pre)
        finally:
            self.agg_expr_depth -= 1
        kind = self.agg_kind_of_text(e)
        if kind is not None:
            self.check_agg_kind(want, kind, line, what)
            return kind, self.agg_slots_of_text(pre, e, kind)
        if want is None:
            raise Rt2Sa3Error("AggValueUnsupported", line,
                              f"{what}: not an aggregate value")
        if want[0] == "vec":
            raise Rt2Sa3Error(
                "VecReturnUnsupported"
                if what in ("return", "tail")
                else "VecTypeMismatch", line,
                f"{what}: expected Vec<i64> value")
        if want[0] in CONT_PREFIX:
            raise Rt2Sa3Error(
                CONT_PREFIX[want[0]] + "ReturnUnsupported"
                if what in ("return", "tail")
                else CONT_PREFIX[want[0]] + "TypeMismatch", line,
                f"{what}: expected {self.agg_kind_name(want)} "
                "value")
        if want[0] == "slice":
            raise Rt2Sa3Error(
                "SliceTypeMismatch", line,
                f"{what}: expected &[i64] value")
        if want[0] in NESTED_KINDS:
            raise Rt2Sa3Error(
                "NestedReturnUnsupported"
                if what in ("return", "tail")
                else "NestedTypeMismatch", line,
                f"{what}: expected "
                f"{self.agg_kind_name(want)} value")
        name = {"struct": "StructTypeMismatch",
                "payload": "PayloadTypeMismatch",
                "string": "StringTypeMismatch"}.get(
                    want[0], "AggTypeMismatch")
        raise Rt2Sa3Error(name, line,
                          f"{what}: expected "
                          f"{self.agg_kind_name(want)} value")

    def agg_return_lines(self, pad, pre, slots, ctx):
        """Store slots[1:] through the hidden out ptr, return
        slot0. All slot expressions are evaluated (hoisted)
        before any store, so a return value reading the target
        of an earlier slot cannot be clobbered."""
        lines = [pad + l for l in pre]
        vals = []
        for v in slots:
            if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|-?\d+", v) \
                    or v in self.variant_of:
                tmp = self.fresh()
                lines.append(f"{pad}let {tmp} = {v}")
                v = tmp
            vals.append(v)
        if ctx["out"] is not None:
            for i, v in enumerate(vals[1:]):
                lines.append(f"{pad}store {ctx['out']}+{i * 8}, "
                             f"{v} as i64")
        lines += self.ret_lines(pad, [], vals[0], agg=True)
        return lines

    def agg_bind_value(self, pad, kw, name, line, mut, kind, pre,
                       slots):
        """let-bind aggregate slots under source name."""
        if kind[0] == "struct":
            emitted = self.declare_struct(name, line, kind[1],
                                          mut)
            inner = ", ".join(
                f"{f}: {v}" for (f, _), v in
                zip(self.structs[kind[1]], slots))
            return [pad + l for l in pre] + \
                [f"{pad}{kw} {emitted} = {kind[1]} {{ {inner} }}"]
        if kind[0] == "payload":
            base = self.declare_payload(name, line, kind[1], mut)
        elif kind[0] == "string":
            base = self.declare_string(name, line, kind[1], mut)
        elif kind[0] == "vec":
            base = self.declare_vec(name, line, mut)
        elif kind[0] in CONT_PREFIX:
            base = self.declare_cont(name, line, kind[0], mut)
        elif kind[0] == "slice":
            base = self.declare_slice(name, line, mut)
        elif kind[0] in NESTED_KINDS:
            base = self.declare_nested(name, line, kind[0], mut)
        else:
            base = self.declare_agg(name, line, kind[0], kind[1],
                                    mut)
        return self.agg_bind_lines(pad, kw, base, pre, slots)

    def agg_store_value(self, pad, name, local, line, kind, pre,
                        slots):
        """Assign aggregate slots to an existing binding."""
        if kind[0] == "struct":
            given = {f: v for (f, _), v in
                     zip(self.structs[kind[1]], slots)}
            return self.struct_field_stores(
                pad, pre, local or name, kind[1], given)
        if kind[0] == "payload":
            base = self.lookup_payload_var(name)[0]
        elif kind[0] == "string":
            base = self.lookup_string(name)[0]
        elif kind[0] in ("vec", "slice"):
            base = self.lookup_vec_var(name)
        elif kind[0] in CONT_PREFIX:
            base = self.lookup_cont_var(name)[0]
        elif kind[0] in NESTED_KINDS:
            base = self.lookup_nested_var(name)[0]
        else:
            base = self.lookup_agg(name)[0]
        return self.agg_store_lines(pad, base, pre, slots, line)

    @staticmethod
    def agg_assign_slots_lines(pad, targets, slots):
        return [f"{pad}{tgt} = ({v}) + 0"
                for tgt, v in zip(targets, slots)]

    def scope_index(self, name):
        for i in range(len(self.scopes) - 1, -1, -1):
            if name in self.scopes[i]:
                return i
        return -1

    # ---------- batch5 fam-vec: Vec<i64> flat fixed cap
    # Slot layout base_0 = len, base_1..base_16 = elems. Every
    # access is bounded by len (never by cap alone), so stale
    # elems past len (after pop/clear) are unreachable. Overflow
    # traps div-by-zero like array OOB: loud, never a silent drop.
    def declare_vec(self, name, line, mut):
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        base = self.fresh().replace("__rt_t", "__rt_u")
        if self.scopes:
            self.scopes[-1][name] = base
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(base)
        if self.binding_kinds:
            self.binding_kinds[-1][name] = "plain"
        self.env_stack[-1][name] = None
        self.vecs[base] = VEC_CAP
        self.agg_mut[base] = mut
        return base

    def lookup_vec_var(self, name):
        emitted = self.lookup_local(name)
        if emitted is not None and emitted in self.vecs:
            return emitted
        return None

    def vec_of_text(self, text):
        core = text.strip().strip("()")
        return core if core in self.vecs else None

    def check_vec_mut(self, base, line, what):
        if base in self.slices:
            raise Rt2Sa3Error(
                "SliceMutateUnsupported", line,
                f"{what} on a &[i64] slice (read-only snapshot)")
        if not self.agg_mut.get(base, False):
            raise Rt2Sa3Error("ImmutableAssign", line,
                              f"{what} needs a let mut Vec binding")

    def trap_if(self, pre, cond):
        trap = self.fresh()
        pre.append(f"if {cond} {{")
        pre.append(f" let {trap} = 1 / 0")
        pre.append("}")

    # ---------- batch8 fam-dyn: Vec<dyn Fn> flat tag dispatch
    def declare_dynvec(self, name, line, mut, arity, ret):
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        if ret is not None:
            raise Rt2Sa3Error(
                "DynVecReturnUnsupported", line,
                "Vec<dyn Fn(..) -> aggregate> element return "
                "not modelled (scalar return only)")
        base = self.fresh().replace("__rt_t", "__rt_u")
        if self.scopes:
            self.scopes[-1][name] = base
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(base)
        if self.binding_kinds:
            self.binding_kinds[-1][name] = "plain"
        self.env_stack[-1][name] = None
        self.agg_mut[base] = mut
        self.dynvecs[base] = {"arity": arity, "ret": ret,
                              "closures": [], "mut": mut,
                              "called": False}
        return base

    def lookup_dynvec(self, name):
        emitted = self.lookup_local(name)
        if emitted is not None and emitted in self.dynvecs:
            return emitted
        return None

    @staticmethod
    def _dynvec_slot(base, i, j):
        """Slot name: elem i, j=0 tag, j=1.. capture slots."""
        return f"{base}_{1 + i * DYNVEC_ELEM_SLOTS + j}"

    def dynvec_push(self, pre, base, info, line):
        """Register closure info in the dynvec dispatch table
        and return its capture slot texts (hoisted)."""
        dv = self.dynvecs[base]
        if len(info["sig"]) != dv["arity"]:
            raise Rt2Sa3Error(
                "ClosureArity", line,
                f"Vec<dyn Fn> closure wants {dv['arity']} "
                f"params, got {len(info['sig'])}")
        if info.get("ret") != dv["ret"]:
            raise Rt2Sa3Error(
                "ClosureTypeMismatch", line,
                "Vec<dyn Fn> closure return mismatch")
        if any(k != ("scalar",) for k in info["sig"]):
            raise Rt2Sa3Error(
                "DynVecClosureUnsupported", line,
                "Vec<dyn Fn> closure params must be scalar")
        caps = self.closure_capture_args(info, line)
        if len(caps) > DYNVEC_CAPCAP:
            raise Rt2Sa3Error(
                "DynVecCaptureUnsupported", line,
                f"closure captures {len(caps)} slots past "
                f"fixed capture cap {DYNVEC_CAPCAP}")
        if info not in dv["closures"]:
            if dv["called"]:
                raise Rt2Sa3Error(
                    "DynVecPushAfterCallUnsupported", line,
                    "pushing a new closure after a v[i](..) "
                    "call site: dispatch table is fixed at "
                    "the call site in this prototype")
            dv["closures"].append(info)
        return self.hoist_args(pre, caps)

    def dynvec_push_lines(self, pre, base, info, line):
        """Runtime push: cap trap before mutating, tag +
        capture slots stored at the len position."""
        caps = self.dynvec_push(pre, base, info, line)
        dv = self.dynvecs[base]
        tag = dv["closures"].index(info) + 1
        self.trap_if(pre, f"{base}_0 >= {DYNVEC_CAP}")
        for i in range(DYNVEC_CAP):
            pre.append(f"if {base}_0 == {i} {{")
            pre.append(
                f" {self._dynvec_slot(base, i, 0)} = {tag}")
            for j in range(DYNVEC_CAPCAP):
                v = caps[j] if j < len(caps) else "0"
                pre.append(
                    f" {self._dynvec_slot(base, i, j + 1)}"
                    f" = {v} + 0")
            pre.append("}")
        pre.append(f"{base}_0 = {base}_0 + 1")

    def dynvec_call(self, pre, base, line):
        """v[idx](args): cursor at '['. OOB traps before arg
        evaluation; tag dispatch over pushed closures."""
        dv = self.dynvecs[base]
        dv["called"] = True
        self.expect("[")
        idx_pre = []
        idx = self.expr(idx_pre)
        self.reject_agg_scalar(idx, line, "index")
        self.check_scalar_text(idx, line)
        self.expect("]")
        if self.peek()[0] != "(":
            raise Rt2Sa3Error(
                "DynVecIndexUnsupported", line,
                "Vec<dyn Fn> element only callable as "
                "v[i](args); it does not escape as a value")
        pre += idx_pre
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+",
                            idx.strip()):
            tmp = self.fresh()
            pre.append(f"let {tmp} = {idx}")
            idx = tmp
        else:
            idx = idx.strip()
        self.trap_if(
            pre, f"({idx} < 0) | ({idx} >= {base}_0)")
        # select tag + capture slots for idx
        tag = self.fresh()
        pre.append(f"let mut {tag} = 0")
        capt = []
        for j in range(DYNVEC_CAPCAP):
            c = self.fresh()
            pre.append(f"let mut {c} = 0")
            capt.append(c)
        for i in range(DYNVEC_CAP):
            pre.append(f"if {idx} == {i} {{")
            pre.append(
                f" {tag} = {self._dynvec_slot(base, i, 0)}"
                " + 0")
            for j in range(DYNVEC_CAPCAP):
                pre.append(
                    f" {capt[j]} = "
                    f"{self._dynvec_slot(base, i, j + 1)}"
                    " + 0")
            pre.append("}")
        self.expect("(")
        args = []
        if self.peek()[0] != ")":
            while True:
                e = self.expr(pre)
                self.check_scalar(e, line, "dyn Fn arg")
                args.append(e)
                if not self.accept(","):
                    break
                if self.peek()[0] == ")":
                    break
        self.expect(")")
        if len(args) != dv["arity"]:
            raise Rt2Sa3Error(
                "ClosureArity", line,
                f"Vec<dyn Fn> call wants {dv['arity']} "
                f"args, got {len(args)}")
        args = self.hoist_args(pre, args)
        res, ok = self.fresh(), self.fresh_flag()
        pre.append(f"let mut {res} = 0")
        pre.append(f"let mut {ok} = 0")
        for n, info in enumerate(dv["closures"]):
            ncaps = sum(cap[3] if len(cap) > 3 else 1
                        for cap in info["captures"])
            pre.append(f"if {tag} == {n + 1} {{")
            tmp = self.fresh()
            call_args = capt[:ncaps] + args
            pre.append(
                f" let {tmp} = call @{info['mangled']}"
                f"({', '.join(call_args)})")
            pre.append(f" {res} = {tmp} + 0")
            pre.append(f" {ok} = 1")
            pre.append("}")
        self.trap_if(pre, f"{ok} == 0")
        return f"({res} + 0)"

    def vec_ctor_ahead(self):
        """At Vec::new/with_capacity (incl. Vec::<i64>::.. and
        std::vec::Vec::..)? Returns the assoc name or None."""
        if not self.vec_builtin:
            return None
        toks, i = self.toks, self.i
        if toks[i][0] != "ID" or self.lookup_local(toks[i][1]):
            return None
        segs = [toks[i][1]]
        j = i
        while toks[j + 1][0] == "::" and toks[j + 2][0] == "ID":
            segs.append(toks[j + 2][1]); j += 2
        if len(segs) >= 2 and segs[-2] == "Vec" and \
                segs[-1] in ("new", "with_capacity", "from",
                             "with_capacity_in"):
            if segs[:-2] and segs[:-2] not in (
                    ["std", "vec"], ["alloc", "vec"], ["vec"]):
                return None
            return segs[-1]
        # Vec::<i64>::new()
        if segs == ["Vec"] and toks[j + 1][0] == "::" and \
                toks[j + 2][0] == "<":
            k = j + 3
            if toks[k][0] == "ID" and toks[k + 1][0] == ">" and \
                    toks[k + 2][0] == "::" and \
                    toks[k + 3][0] == "ID" and \
                    toks[k + 3][1] in ("new", "with_capacity"):
                return toks[k + 3][1]
        return None

    def vec_value_ahead(self):
        """Cursor at a Vec value (ctor / vec! / vec var / call to
        a Vec-returning fn)? Only consulted in Vec contexts."""
        t = self.peek()
        if t[0] == "ID" and t[1] == "vec" and \
                self.peek(1)[0] == "!" and self.vec_builtin and \
                self.lookup_local("vec") is None:
            return True
        if self.vec_ctor_ahead() is not None:
            return True
        if t[0] == "ID" and self.lookup_vec_var(t[1]) and \
                not self.lookup_cont_var(t[1])[0] and \
                self.peek(1)[0] in (";", ",", ")", "}", "]"):
            return True
        if t[0] == "ID" and self.fn_ret.get(t[1]) == ("vec", "i64") and \
                self.peek(1)[0] == "(" and \
                self.lookup_local(t[1]) is None:
            return True
        if t[0] == "(":
            save = self.i
            self.i += 1
            ok = self.vec_value_ahead()
            self.i = save
            return ok
        return False

    def vec_value_terminator(self):
        """Token kind just past a whole Vec value at the cursor
        (ctor / vec! / var / Vec-return call, optionally
        parenthesised), or None. Lets whole-value contexts tell
        `return make();` (Vec value) from `return make().len();`
        (scalar postfix on a materialised Vec temp)."""
        if not self.vec_value_ahead():
            return None
        toks, i = self.toks, self.i
        t = toks[i]
        if t[0] == "(":
            return toks[self._match_bracket(i) + 1][0]
        if t[0] == "ID" and t[1] == "vec" and toks[i + 1][0] == "!":
            return toks[self._match_bracket(i + 2) + 1][0]
        if self.vec_ctor_ahead() is not None:
            j = i
            while toks[j][0] != "(":
                j += 1
            return toks[self._match_bracket(j) + 1][0]
        if t[0] == "ID" and self.lookup_vec_var(t[1]):
            return toks[i + 1][0]
        if t[0] == "ID" and toks[i + 1][0] == "(":
            return toks[self._match_bracket(i + 1) + 1][0]
        return None

    def vec_value_slots(self, pre, line, what):
        """Parse a Vec value at the cursor; return 17 slot texts
        (len first). Side-effecting parts hoist into pre."""
        t = self.peek()
        if t[0] == "(":
            self.next()
            slots = self.vec_value_slots(pre, line, what)
            if self.peek()[0] != ")":
                raise Rt2Sa3Error(
                    "VecValueUnsupported", self.peek()[2],
                    "Vec inside a tuple/other aggregate value")
            self.next()
            return slots
        if t[0] == "ID" and t[1] == "vec" and \
                self.peek(1)[0] == "!" and self.vec_builtin:
            return self.vec_macro_slots(pre, line)
        ctor = self.vec_ctor_ahead()
        if ctor is not None:
            return self.vec_ctor_slots(pre, ctor)
        if t[0] == "ID":
            base = self.lookup_vec_var(t[1])
            if base is not None:
                if self.closure_stack and \
                        self.scope_index(t[1]) < \
                        self.closure_stack[-1]["scope_depth"]:
                    raise Rt2Sa3Error(
                        "ClosureCaptureUnsupported", t[2],
                        f"{t[1]}: Vec capture not modelled")
                self.next()
                return [f"{base}_{i}" for i in range(VEC_SLOTS)]
            if self.fn_ret.get(t[1]) == ("vec", "i64") and \
                    self.peek(1)[0] == "(" and \
                    self.lookup_local(t[1]) is None:
                # unified fam-ret ABI: agg_value_elems eats the
                # call (slot0=len return word, elems via out-ptr)
                _kind, slots = self.agg_value_elems(
                    pre, ("vec", "i64"), line, what)
                return slots
        raise Rt2Sa3Error("VecValueUnsupported", t[2],
                          f"{what}: expected Vec::new / "
                          "Vec::with_capacity / vec![..] / Vec "
                          "variable / Vec-returning call")

    def vec_macro_slots(self, pre, line):
        self.next()  # vec
        self.expect("!")
        if self.peek()[0] != "[":
            raise Rt2Sa3Error("VecMacroUnsupported", line,
                              "only vec![..] form")
        self.next()
        elems = []
        if self.peek()[0] != "]":
            e = self.expr(pre)
            self.check_scalar_text(e, line)
            if self.accept(";"):
                # vec![e; n]: e once, n bounded by cap, trap past
                n_pre = []
                n = self.expr(n_pre)
                self.check_scalar_text(n, line)
                pre += n_pre
                self.expect("]")
                ev, nv = self.fresh(), self.fresh()
                pre.append(f"let {ev} = ({e}) + 0")
                pre.append(f"let {nv} = ({n}) + 0")
                self.trap_if(pre, f"({nv} < 0) | ({nv} > {VEC_CAP})")
                slots = [nv]
                for i in range(VEC_CAP):
                    s = self.fresh()
                    pre.append(f"let mut {s} = 0")
                    pre.append(f"if {i} < {nv} {{")
                    pre.append(f" {s} = {ev} + 0")
                    pre.append("}")
                    slots.append(s)
                return slots
            elems.append(e)
            while self.accept(","):
                if self.peek()[0] == "]":
                    break
                e = self.expr(pre)
                self.check_scalar_text(e, line)
                elems.append(e)
        self.expect("]")
        if len(elems) > VEC_CAP:
            raise Rt2Sa3Error("VecCapacityUnsupported", line,
                              f"vec![..] with {len(elems)} elems "
                              f"past fixed cap {VEC_CAP}")
        return [str(len(elems))] + elems + \
            ["0"] * (VEC_CAP - len(elems))

    def vec_ctor_slots(self, pre, ctor):
        line = self.peek()[2]
        # consume path segments / turbofish up to the assoc name
        while True:
            seg = self.next()
            if seg[1] == ctor and self.peek()[0] == "(":
                break
            if self.peek()[0] == "::" and self.peek(1)[0] == "<":
                self.next(); self.next()  # :: <
                et = self.expect("ID")
                if et[1] not in TYPES:
                    raise Rt2Sa3Error("VecElemTypeUnsupported",
                                      et[2], f"Vec<{et[1]}>")
                self.expect(">")
                self.expect("::")
                continue
            self.expect("::")
        if ctor == "new":
            self.expect("("); self.expect(")")
            return ["0"] * VEC_SLOTS
        if ctor == "with_capacity":
            self.expect("(")
            e = self.expr(pre)
            self.check_scalar_text(e, line)
            self.expect(")")
            nv = self.fresh()
            pre.append(f"let {nv} = ({e}) + 0")
            self.trap_if(pre, f"({nv} < 0) | ({nv} > {VEC_CAP})")
            return ["0"] * VEC_SLOTS
        raise Rt2Sa3Error("VecMethodUnsupported", line,
                          f"Vec::{ctor}")

    def vec_select(self, pre, base, idx_text, line):
        """Variable-index read bounded by len; OOB traps."""
        idx = idx_text
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", idx):
            idx = self.fresh()
            pre.append(f"let {idx} = {idx_text}")
        res, ok = self.fresh(), self.fresh_flag()
        pre.append(f"let mut {res} = 0")
        pre.append(f"let mut {ok} = 0")
        for i in range(VEC_CAP):
            pre.append(f"if {idx} == {i} {{")
            pre.append(f" if {i} < {base}_0 {{")
            pre.append(f"  {res} = {base}_{i + 1} + 0")
            pre.append(f"  {ok} = 1")
            pre.append(" }")
            pre.append("}")
        self.trap_if(pre, f"{ok} == 0")
        return f"({res} + 0)"

    def pop_ahead(self):
        t = self.peek()
        return t[0] == "ID" and self.lookup_vec_var(t[1]) and \
            not self.lookup_cont_var(t[1])[0] and \
            self.peek(1)[0] == "." and \
            self.peek(2)[0] == "ID" and self.peek(2)[1] == "pop" and \
            self.peek(3)[0] == "("

    def vec_pop_slots(self, pre):
        """v.pop() -> Option slots [tag, val]; len decrements
        only when non-empty. Caller checked pop_ahead."""
        name = self.next()
        base = self.lookup_vec_var(name[1])
        self.check_vec_mut(base, name[2], "pop")
        self.next(); self.next()  # . pop
        self.expect("("); self.expect(")")
        tag, val = self.fresh(), self.fresh()
        pre.append(f"let mut {tag} = 0")
        pre.append(f"let mut {val} = 0")
        pre.append(f"if {base}_0 > 0 {{")
        pre.append(f" {tag} = 1")
        for i in range(VEC_CAP):
            pre.append(f" if {base}_0 == {i + 1} {{")
            pre.append(f"  {val} = {base}_{i + 1} + 0")
            pre.append(" }")
        pre.append(f" {base}_0 = {base}_0 - 1")
        pre.append("}")
        return [tag, val]


    # ---------- batch7 fam-nested: nested containers flat
    def declare_nested(self, name, line, kind, mut):
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        base = self.fresh().replace("__rt_t", "__rt_u")
        if self.scopes:
            self.scopes[-1][name] = base
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(base)
        if self.binding_kinds:
            self.binding_kinds[-1][name] = "plain"
        self.env_stack[-1][name] = None
        self.nested[base] = kind
        self.agg_mut[base] = mut
        return base

    def lookup_nested_var(self, name):
        emitted = self.lookup_local(name)
        if emitted is not None and emitted in self.nested:
            return emitted, self.nested[emitted]
        return None, None

    def check_nested_mut(self, base, line, what):
        if not self.agg_mut.get(base, False):
            raise Rt2Sa3Error(
                "ImmutableAssign", line,
                f"{what} needs a let mut "
                f"{NESTED_NAME[self.nested[base]]} binding")

    def _nested_capture_check(self, name, line):
        if self.closure_stack and \
                self.scope_index(name) < \
                self.closure_stack[-1]["scope_depth"]:
            raise Rt2Sa3Error(
                "ClosureCaptureUnsupported", line,
                f"{name}: nested container capture not modelled")

    @staticmethod
    def _nested_kind_of_vals(vals):
        """Exact nested type token values -> kind or None.
        `>>` is expanded; a std::vec::/alloc::vec::/vec:: prefix
        on the outer Vec is stripped."""
        out = []
        for v in vals:
            if v == ">>":
                out += [">", ">"]
            elif v == ">>=":
                out += [">", ">="]
            else:
                out.append(v)
        for pre in (["std", "::", "vec", "::"],
                    ["alloc", "::", "vec", "::"], ["vec", "::"]):
            if out[:len(pre)] == pre:
                out = out[len(pre):]
                break
        # classification only (ty() is the loud checker): a
        # return-type scan may carry trailing tokens
        out = out[:7]
        if len(out) == 7 and out[0] == "Vec" and out[1] == "<" \
                and out[3] == "<" and out[4] in TYPES and \
                out[5] == ">" and out[6] == ">":
            if out[2] == "Vec":
                return "vecvec", "i64"
            if out[2] == "Option":
                return "vecopt", "i64"
        if len(out) == 7 and out[0] == "Option" and \
                out[1] == "<" and out[2] == "Vec" and \
                out[3] == "<" and out[4] in TYPES and \
                out[5] == ">" and out[6] == ">":
            return "optvec", "i64"
        return None

    def _nested_macro_elem_kind(self):
        """vec![ <elem> ..] at cursor: 'vecvec' if the first
        element is a vec! macro, 'vecopt' if Some/None, else
        None. Cursor must be at `vec`."""
        toks, i = self.toks, self.i
        if not (toks[i][0] == "ID" and toks[i][1] == "vec" and
                toks[i + 1][0] == "!" and toks[i + 2][0] == "["):
            return None
        j = i + 3
        if toks[j][0] == "]":
            return None
        if toks[j][0] == "ID" and toks[j][1] == "vec" and \
                toks[j + 1][0] == "!":
            # vec![vec![..][0]] is a scalar Vec, not nested:
            # the inner macro must be the whole element
            end = self._match_bracket(j + 2) + 1
            if toks[end][0] in (",", "]", ";"):
                return "vecvec"
            return None
        if toks[j][0] == "ID" and toks[j][1] in ("Some", "None") \
                and "Option" in self.builtins and \
                self.lookup_local(toks[j][1]) is None:
            return "vecopt"
        if toks[j][0] == "ID" and toks[j][1] == "Option" and \
                toks[j + 1][0] == "::" and \
                toks[j + 2][0] == "ID" and \
                toks[j + 2][1] in ("Some", "None"):
            return "vecopt"
        return None

    def _some_vec_ahead(self):
        """Some(vec![..] / Vec::.. / vec var / Vec-return call)
        or Option::Some(..) at cursor?"""
        toks, i = self.toks, self.i
        j = None
        if toks[i][0] == "ID" and toks[i][1] == "Some" and \
                "Option" in self.builtins and \
                self.lookup_local("Some") is None and \
                toks[i + 1][0] == "(":
            j = i + 2
        elif toks[i][0] == "ID" and toks[i][1] == "Option" and \
                toks[i + 1][0] == "::" and \
                toks[i + 2][0] == "ID" and \
                toks[i + 2][1] == "Some" and \
                toks[i + 3][0] == "(":
            j = i + 4
        if j is None:
            return False
        t = toks[j]
        # the inner Vec must be the WHOLE Some(..) argument:
        # Some(v[0]) is a scalar Option, not Option<Vec<..>>
        if t[0] == "ID" and t[1] == "vec" and \
                toks[j + 1][0] == "!":
            end = self._match_bracket(j + 2) + 1
            return toks[end][0] == ")"
        if t[0] == "ID" and self.lookup_vec_var(t[1]) and \
                not self.lookup_cont_var(t[1])[0]:
            return toks[j + 1][0] == ")"
        if t[0] == "ID" and t[1] in ("Vec", "std", "alloc"):
            k = j
            while toks[k][0] not in ("(", ";", "}", "EOF"):
                k += 1
            if toks[k][0] != "(":
                return False
            end = self._match_bracket(k) + 1
            return toks[end][0] == ")"
        if t[0] == "ID" and \
                self.fn_ret.get(t[1]) == ("vec", "i64") and \
                toks[j + 1][0] == "(":
            end = self._match_bracket(j + 1) + 1
            return toks[end][0] == ")"
        return False

    def nested_value_ahead(self, want=None):
        """Cursor at a nested-container value form (macro /
        Some(vec) / nested var / nested-return call / vecvec
        pop), or at a Vec ctor/macro/None under a nested want?"""
        t = self.peek()
        if t[0] == "(":
            save = self.i
            self.i += 1
            try:
                return self.nested_value_ahead(want)
            finally:
                self.i = save
        if self._nested_macro_elem_kind() is not None:
            return True
        if self._some_vec_ahead():
            return True
        if t[0] == "ID":
            _b, _k = self.lookup_nested_var(t[1])
            if _b is not None and self.peek(1)[0] in (
                    ";", ",", ")", "}", "]"):
                return True
            if _k == "vecvec" and self.peek(1)[0] == "." and \
                    self.peek(2)[0] == "ID" and \
                    self.peek(2)[1] == "pop" and \
                    self.peek(3)[0] == "(":
                return True
            if self.fn_ret.get(t[1]) is not None and \
                    self.fn_ret[t[1]][0] in NESTED_KINDS and \
                    self.peek(1)[0] == "(" and \
                    self.lookup_local(t[1]) is None:
                return True
        if want is not None and want[0] in NESTED_KINDS:
            if self.vec_ctor_ahead() is not None:
                return want[0] in ("vecvec", "vecopt")
            if t[0] == "ID" and t[1] == "vec" and \
                    self.peek(1)[0] == "!":
                return want[0] in ("vecvec", "vecopt")
            if want[0] == "optvec" and t[0] == "ID" and \
                    t[1] in ("Some", "None", "Option"):
                return True
        return False

    def nested_value_terminator(self, want=None):
        if not self.nested_value_ahead(want):
            return None
        toks, i = self.toks, self.i
        t = toks[i]
        if t[0] == "(":
            return toks[self._match_bracket(i) + 1][0]
        if t[0] == "ID" and t[1] == "vec" and toks[i + 1][0] == "!":
            return toks[self._match_bracket(i + 2) + 1][0]
        if self._some_vec_ahead() or \
                (t[0] == "ID" and t[1] in ("Some", "Option")):
            j = i
            while toks[j][0] != "(":
                j += 1
            return toks[self._match_bracket(j) + 1][0]
        if t[0] == "ID" and t[1] == "None":
            return toks[i + 1][0]
        if self.vec_ctor_ahead() is not None:
            j = i
            while toks[j][0] != "(":
                j += 1
            return toks[self._match_bracket(j) + 1][0]
        if t[0] == "ID" and self.lookup_nested_var(t[1])[0]:
            if self.peek(1)[0] == ".":
                return toks[self._match_bracket(i + 3) + 1][0]
            return toks[i + 1][0]
        if t[0] == "ID" and toks[i + 1][0] == "(":
            return toks[self._match_bracket(i + 1) + 1][0]
        return None

    def nested_elem_ahead(self):
        """v[i] on vecvec/vecopt, o.unwrap()/unwrap_or(..) on
        optvec: an inner Vec / Option value form."""
        t = self.peek()
        if t[0] != "ID":
            return False
        _b, k = self.lookup_nested_var(t[1])
        if _b is None:
            return False
        if k in ("vecvec", "vecopt") and self.peek(1)[0] == "[":
            return True
        if k == "optvec" and self.peek(1)[0] == "." and \
                self.peek(2)[0] == "ID" and \
                self.peek(2)[1] in ("unwrap", "unwrap_or") and \
                self.peek(3)[0] == "(":
            return True
        return False

    def nested_elem_terminator(self):
        if not self.nested_elem_ahead():
            return None
        toks, i = self.toks, self.i
        if toks[i + 1][0] == "[":
            return toks[self._match_bracket(i + 1) + 1][0]
        return toks[self._match_bracket(i + 3) + 1][0]

    def _nested_inner_vec_slots(self, pre, line, what):
        """One inner Vec value -> 9 slots (len + cap8 elems);
        a longer inner Vec traps before any store."""
        if self.nested_elem_ahead():
            _k, slots = self.agg_value_elems(
                pre, ("vec", "i64"), line, what)
        else:
            slots = self.vec_value_slots(pre, line, what)
        if re.fullmatch(r"\d+", slots[0].strip()):
            if int(slots[0]) > NEST_INNER_CAP:
                raise Rt2Sa3Error(
                    "NestedCapExceeded", line,
                    f"inner Vec of {slots[0]} elems past nested "
                    f"inner cap {NEST_INNER_CAP}")
        else:
            self.trap_if(
                pre, f"({slots[0]} < 0) | "
                     f"({slots[0]} > {NEST_INNER_CAP})")
        return slots[:1 + NEST_INNER_CAP]

    def nested_value_slots(self, pre, want, line, what):
        """Parse a nested value; return (kind, slots)."""
        t = self.peek()
        if t[0] == "(":
            self.next()
            kind, slots = self.nested_value_slots(
                pre, want, line, what)
            self.expect(")")
            return kind, slots
        # vec![..] macro, element kind from want or first elem
        if t[0] == "ID" and t[1] == "vec" and \
                self.peek(1)[0] == "!":
            mk = self._nested_macro_elem_kind()
            kind = want[0] if want is not None and \
                want[0] in ("vecvec", "vecopt") else mk
            if kind is None:
                raise Rt2Sa3Error(
                    "NestedValueUnsupported", t[2],
                    f"{what}: vec![..] element kind not nested")
            return kind, self._nested_macro_slots(
                pre, kind, line)
        # Some(inner Vec) / None under optvec
        if self._some_vec_ahead() or (
                want is not None and want[0] == "optvec" and
                t[0] == "ID" and
                t[1] in ("Some", "None", "Option")):
            if t[1] == "Option":
                self.next(); self.expect("::")
                var = self.expect("ID")
            else:
                var = self.next()
            if var[1] == "None":
                if self.peek()[0] == "(":
                    raise Rt2Sa3Error(
                        "EnumVariantFormUnsupported", var[2],
                        "None is a unit variant")
                return "optvec", ["0"] * OPTVEC_SLOTS
            if var[1] != "Some":
                raise Rt2Sa3Error(
                    "NestedValueUnsupported", var[2],
                    f"Option::{var[1]}")
            self.expect("(")
            inner = self.vec_value_slots(pre, line, what)
            self.expect(")")
            return "optvec", ["1"] + inner
        # Vec::new/with_capacity under a nested want
        ctor = self.vec_ctor_ahead()
        if ctor is not None and want is not None and \
                want[0] in ("vecvec", "vecopt"):
            kind = want[0]
            cap = NEST_OUTER_CAP if kind == "vecvec" \
                else VECOPT_CAP
            # consume path up to assoc name (no turbofish here:
            # vec_ctor_ahead only claims scalar turbofish)
            while True:
                seg = self.next()
                if seg[1] == ctor and self.peek()[0] == "(":
                    break
                if self.peek()[0] == "::" and \
                        self.peek(1)[0] == "<":
                    self.next(); self.next()
                    et = self.expect("ID")
                    raise Rt2Sa3Error(
                        "NestedCtorUnsupported", et[2],
                        "turbofish nested Vec ctor; annotate "
                        "the binding instead")
                self.expect("::")
            if ctor == "new":
                self.expect("("); self.expect(")")
            elif ctor == "with_capacity":
                self.expect("(")
                e = self.expr(pre)
                self.check_scalar_text(e, line)
                self.expect(")")
                nv = self.fresh()
                pre.append(f"let {nv} = ({e}) + 0")
                self.trap_if(
                    pre, f"({nv} < 0) | ({nv} > {cap})")
            else:
                raise Rt2Sa3Error(
                    "VecMethodUnsupported", line, f"Vec::{ctor}")
            return kind, ["0"] * NESTED_SLOTS[kind]
        if t[0] == "ID":
            base, kind = self.lookup_nested_var(t[1])
            if base is not None:
                if self.peek(1)[0] == "." and \
                        self.peek(2)[0] == "ID" and \
                        self.peek(2)[1] == "pop":
                    self._nested_capture_check(t[1], t[2])
                    return "optvec", self.nested_pop_slots(pre)
                self._nested_capture_check(t[1], t[2])
                self.next()
                return kind, [f"{base}_{i}" for i in
                              range(NESTED_SLOTS[kind])]
        raise Rt2Sa3Error(
            "NestedValueUnsupported", t[2],
            f"{what}: expected vec![vec![..]] / "
            "vec![Some(..)] / Some(vec![..]) / nested variable "
            "/ nested-returning call")

    def _nested_macro_slots(self, pre, kind, line):
        self.next()  # vec
        self.expect("!")
        if self.peek()[0] != "[":
            raise Rt2Sa3Error("VecMacroUnsupported", line,
                              "only vec![..] form")
        self.next()
        cap = NEST_OUTER_CAP if kind == "vecvec" else VECOPT_CAP
        width = (1 + NEST_INNER_CAP) if kind == "vecvec" else 2

        def elem_slots():
            if kind == "vecvec":
                return self._nested_inner_vec_slots(
                    pre, line, "vec! element")
            _en, slots = self.payload_value_elems(
                pre, "Option", line, "vec! element")
            return slots

        elems = []
        if self.peek()[0] != "]":
            first = elem_slots()
            if self.accept(";"):
                n_pre = []
                n = self.expr(n_pre)
                self.check_scalar_text(n, line)
                pre += n_pre
                self.expect("]")
                nv = self.fresh()
                pre.append(f"let {nv} = ({n}) + 0")
                self.trap_if(
                    pre, f"({nv} < 0) | ({nv} > {cap})")
                slots = [nv]
                for i in range(cap):
                    for w in range(width):
                        s = self.fresh()
                        pre.append(f"let mut {s} = 0")
                        pre.append(f"if {i} < {nv} {{")
                        pre.append(f" {s} = ({first[w]}) + 0")
                        pre.append("}")
                        slots.append(s)
                return slots
            elems.append(first)
            while self.accept(","):
                if self.peek()[0] == "]":
                    break
                elems.append(elem_slots())
        self.expect("]")
        if len(elems) > cap:
            raise Rt2Sa3Error(
                "NestedCapExceeded", line,
                f"vec![..] with {len(elems)} elems past "
                f"nested cap {cap}")
        slots = [str(len(elems))]
        for e in elems:
            slots += e
        slots += ["0"] * (NESTED_SLOTS[kind] - len(slots))
        return slots

    def nested_pop_slots(self, pre):
        """v.pop() on vecvec -> Option<Vec> slots; len
        decrements only when non-empty. Caller checked form."""
        name = self.next()
        base, kind = self.lookup_nested_var(name[1])
        self.check_nested_mut(base, name[2], "pop")
        self.next(); self.next()  # . pop
        self.expect("("); self.expect(")")
        tag = self.fresh()
        pre.append(f"let mut {tag} = 0")
        inner = []
        for w in range(VEC_SLOTS):
            s = self.fresh()
            pre.append(f"let mut {s} = 0")
            inner.append(s)
        pre.append(f"if {base}_0 > 0 {{")
        pre.append(f" {tag} = 1")
        for i in range(NEST_OUTER_CAP):
            off = 1 + i * (1 + NEST_INNER_CAP)
            pre.append(f" if {base}_0 == {i + 1} {{")
            for w in range(1 + NEST_INNER_CAP):
                pre.append(
                    f"  {inner[w]} = {base}_{off + w} + 0")
            pre.append(" }")
        pre.append(f" {base}_0 = {base}_0 - 1")
        pre.append("}")
        return [tag] + inner

    def nested_index_temp(self, pre, base, kind, idx, line):
        """v[idx] read: snapshot temp (inner Vec for vecvec,
        Option payload for vecopt); OOB traps before copy."""
        cap = NEST_OUTER_CAP if kind == "vecvec" else VECOPT_CAP
        width = (1 + NEST_INNER_CAP) if kind == "vecvec" else 2
        idxv = idx
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+",
                            idxv.strip()):
            idxv = self.fresh()
            pre.append(f"let {idxv} = {idx}")
        else:
            idxv = idxv.strip()
        if re.fullmatch(r"\d+", idxv) and int(idxv) >= cap:
            raise Rt2Sa3Error(
                "NestedIndexOutOfBounds", line,
                f"{idxv} >= nested cap {cap}")
        self.trap_if(
            pre, f"({idxv} < 0) | ({idxv} >= {base}_0)")
        out_w = VEC_SLOTS if kind == "vecvec" else 2
        slots = []
        for w in range(out_w):
            s = self.fresh()
            pre.append(f"let mut {s} = 0")
            slots.append(s)
        for i in range(cap):
            off = 1 + i * width
            pre.append(f"if {idxv} == {i} {{")
            for w in range(width):
                pre.append(
                    f" {slots[w]} = {base}_{off + w} + 0")
            pre.append("}")
        if kind == "vecvec":
            tmp = self.materialize_agg(
                pre, ("vec", "i64"), slots)
            self.nested_snap.add(tmp)
            return tmp
        pbase = self.fresh().replace("__rt_t", "__rt_u")
        self.payloads[pbase] = ("Option", 2)
        self.agg_mut[pbase] = True
        pre.append(f"let mut {pbase}_0 = {slots[0]} + 0")
        pre.append(f"let mut {pbase}_1 = {slots[1]} + 0")
        return pbase

    def nested_method(self, pre, base, f):
        kind = self.nested[base]
        meth = f[1]
        if kind in ("vecvec", "vecopt"):
            if meth in ("len", "is_empty", "capacity"):
                self.expect("("); self.expect(")")
                if meth == "len":
                    return f"({base}_0 + 0)"
                if meth == "is_empty":
                    return f"({base}_0 == 0)"
                return str(NEST_OUTER_CAP if kind == "vecvec"
                           else VECOPT_CAP)
            if meth == "pop" and kind == "vecvec":
                # receiver already consumed by atom; rebuild
                # the pop from base (nested_pop_slots wants
                # the source name, so inline via a fake rewind
                # is impossible -- do it here)
                self.check_nested_mut(base, f[2], "pop")
                self.expect("("); self.expect(")")
                tag = self.fresh()
                pre.append(f"let mut {tag} = 0")
                inner = []
                for w in range(VEC_SLOTS):
                    s = self.fresh()
                    pre.append(f"let mut {s} = 0")
                    inner.append(s)
                pre.append(f"if {base}_0 > 0 {{")
                pre.append(f" {tag} = 1")
                for i in range(NEST_OUTER_CAP):
                    off = 1 + i * (1 + NEST_INNER_CAP)
                    pre.append(f" if {base}_0 == {i + 1} {{")
                    for w in range(1 + NEST_INNER_CAP):
                        pre.append(
                            f"  {inner[w]} = "
                            f"{base}_{off + w} + 0")
                    pre.append(" }")
                pre.append(f" {base}_0 = {base}_0 - 1")
                pre.append("}")
                return self.materialize_agg(
                    pre, ("optvec", "i64"), [tag] + inner)
            if meth == "pop":
                raise Rt2Sa3Error(
                    "NestedPopUnsupported", f[2],
                    "Vec<Option<..>>.pop() is "
                    "Option<Option<..>>, not eaten; pop as a "
                    "statement to discard")
            if meth in ("push", "clear"):
                raise Rt2Sa3Error(
                    "NestedMethodUnsupported", f[2],
                    f"{meth} is a statement, not a value")
            if meth in ("iter", "into_iter") or \
                    meth in self.ITER_METHODS:
                raise Rt2Sa3Error(
                    "IteratorUnsupported", f[2],
                    f"{NESTED_NAME[kind]}.{meth}() chain not "
                    "eaten; for x in v iterates a snapshot")
            raise Rt2Sa3Error(
                "MethodUnsupported", f[2],
                f"{NESTED_NAME[kind]}.{meth}")
        # optvec
        if meth in ("is_some", "is_none"):
            self.expect("("); self.expect(")")
            return f"({base}_0 == {1 if meth == 'is_some' else 0})"
        if meth == "unwrap":
            self.expect("("); self.expect(")")
            self.trap_if(pre, f"{base}_0 != 1")
            return self.materialize_agg(
                pre, ("vec", "i64"),
                [f"{base}_{i + 1}" for i in range(VEC_SLOTS)])
        if meth == "unwrap_or":
            self.expect("(")
            dflt = self.vec_value_slots(pre, f[2], "unwrap_or")
            self.expect(")")
            slots = []
            for w in range(VEC_SLOTS):
                s = self.fresh()
                pre.append(f"let mut {s} = ({dflt[w]}) + 0")
                slots.append(s)
            pre.append(f"if {base}_0 == 1 {{")
            for w in range(VEC_SLOTS):
                pre.append(f" {slots[w]} = {base}_{w + 1} + 0")
            pre.append("}")
            return self.materialize_agg(
                pre, ("vec", "i64"), slots)
        raise Rt2Sa3Error(
            "MethodUnsupported", f[2],
            f"Option<Vec<scalar>>.{meth}")


    def nested_stmt(self, pad, t):
        """Nested mutating statements: v.push(inner)/clear/pop,
        v[i] = inner, v[i][j] op= e, v[i].push/pop/clear.
        Returns lines or None (not a nested statement form).
        Every cap/OOB trap fires before any store."""
        if t[0] != "ID":
            return None
        base, kind = self.lookup_nested_var(t[1])
        if base is None:
            return None
        # v.push(..) / v.clear() / v.pop();
        if self.peek(1)[0] == "." and self.peek(2)[0] == "ID" \
                and self.peek(2)[1] in ("push", "clear", "pop") \
                and self.peek(3)[0] == "(":
            meth = self.peek(2)[1]
            if kind == "optvec":
                raise Rt2Sa3Error(
                    "NestedMethodUnsupported", t[2],
                    f"Option<Vec<scalar>>.{meth}")
            self.check_nested_mut(base, t[2], meth)
            self._nested_capture_check(t[1], t[2])
            self.next(); self.next(); self.next()
            self.expect("(")
            pre = []
            if meth == "push":
                if kind == "vecvec":
                    slots = self._nested_inner_vec_slots(
                        pre, t[2], "push")
                    cap, width = NEST_OUTER_CAP, \
                        1 + NEST_INNER_CAP
                else:
                    _en, slots = self.payload_value_elems(
                        pre, "Option", t[2], "push")
                    cap, width = VECOPT_CAP, 2
                self.expect(")"); self.expect(";")
                vals = []
                for v in slots:
                    tmp = self.fresh()
                    pre.append(f"let {tmp} = ({v}) + 0")
                    vals.append(tmp)
                self.trap_if(pre, f"{base}_0 >= {cap}")
                for i in range(cap):
                    off = 1 + i * width
                    pre.append(f"if {base}_0 == {i} {{")
                    for w in range(width):
                        pre.append(
                            f" {base}_{off + w} = {vals[w]} + 0")
                    pre.append("}")
                pre.append(f"{base}_0 = {base}_0 + 1")
                return [pad + l for l in pre]
            self.expect(")"); self.expect(";")
            if meth == "clear":
                return [f"{pad}{base}_0 = 0"]
            # pop discard
            pre.append(f"if {base}_0 > 0 {{")
            pre.append(f" {base}_0 = {base}_0 - 1")
            pre.append("}")
            return [pad + l for l in pre]
        # v[idx] ... forms
        if self.peek(1)[0] != "[":
            return None
        depth, j = 0, self.i + 1
        while j < len(self.toks):
            if self.toks[j][0] == "[":
                depth += 1
            elif self.toks[j][0] == "]":
                depth -= 1
                if depth == 0:
                    break
            j += 1
        after = self.toks[j + 1][0]
        inner_meth = after == "." and \
            self.toks[j + 2][0] == "ID" and \
            self.toks[j + 2][1] in ("push", "pop", "clear") and \
            self.toks[j + 3][0] == "("
        if after not in ("=", "[") + COMPOUND_ALL and \
                not inner_meth:
            return None
        if kind == "optvec":
            raise Rt2Sa3Error(
                "NestedIndexUnsupported", t[2],
                "Option<Vec<..>> index write; unwrap() first")
        if after in COMPOUND_ALL:
            raise Rt2Sa3Error(
                "NestedValueUnsupported", t[2],
                "compound assign on a nested element")
        self.check_nested_mut(base, t[2], "index write")
        self._nested_capture_check(t[1], t[2])
        cap = NEST_OUTER_CAP if kind == "vecvec" else VECOPT_CAP
        width = (1 + NEST_INNER_CAP) if kind == "vecvec" else 2
        self.next(); self.next()  # name [
        idx_pre = []
        idx = self.expr(idx_pre)
        self.check_scalar_text(idx, t[2])
        self.expect("]")
        lines = [pad + l for l in idx_pre]
        idxv = idx.strip()
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", idxv):
            idxv = self.fresh()
            lines.append(f"{pad}let {idxv} = {idx}")
        if re.fullmatch(r"\d+", idxv) and int(idxv) >= cap:
            raise Rt2Sa3Error(
                "NestedIndexOutOfBounds", t[2],
                f"{idxv} >= nested cap {cap}")

        def trap_oob():
            tp = []
            self.trap_if(
                tp, f"({idxv} < 0) | ({idxv} >= {base}_0)")
            return [pad + l for l in tp]

        if after == "=":
            self.next()
            pre = []
            if kind == "vecvec":
                slots = self._nested_inner_vec_slots(
                    pre, t[2], "index assign")
            else:
                _en, slots = self.payload_value_elems(
                    pre, "Option", t[2], "index assign")
            self.expect(";")
            lines += [pad + l for l in pre]
            vals = []
            for v in slots:
                tmp = self.fresh()
                lines.append(f"{pad}let {tmp} = ({v}) + 0")
                vals.append(tmp)
            lines += trap_oob()
            for i in range(cap):
                off = 1 + i * width
                lines.append(f"{pad}if {idxv} == {i} {{")
                for w in range(width):
                    lines.append(
                        f"{pad} {base}_{off + w} = {vals[w]} + 0")
                lines.append(f"{pad}}}")
            return lines
        if after == "[":
            if kind != "vecvec":
                raise Rt2Sa3Error(
                    "NestedIndexUnsupported", t[2],
                    "double index only on Vec<Vec<..>>")
            self.next()  # [
            idx2_pre = []
            idx2 = self.expr(idx2_pre)
            self.check_scalar_text(idx2, t[2])
            self.expect("]")
            op = self.next()[0]
            if op not in ("=",) + COMPOUND_ALL:
                raise Rt2Sa3Error(
                    "NestedIndexUnsupported", t[2],
                    "v[i][j] write form")
            pre = []
            e = self.expr(pre)
            self.check_scalar_text(e, t[2])
            self.expect(";")
            lines += [pad + l for l in idx2_pre]
            idx2v = idx2.strip()
            if not re.fullmatch(
                    r"[A-Za-z_][A-Za-z0-9_]*|\d+", idx2v):
                idx2v = self.fresh()
                lines.append(f"{pad}let {idx2v} = {idx2}")
            if re.fullmatch(r"\d+", idx2v) and \
                    int(idx2v) >= NEST_INNER_CAP:
                raise Rt2Sa3Error(
                    "NestedIndexOutOfBounds", t[2],
                    f"{idx2v} >= nested inner cap "
                    f"{NEST_INNER_CAP}")
            lines += [pad + l for l in pre]
            # current inner snapshot (traps outer OOB), then
            # inner OOB trap, all before any store
            sel_pre = []
            tmp = self.nested_index_temp(
                sel_pre, base, kind, idxv, t[2])
            lines += [pad + l for l in sel_pre]
            lines += trap_oob()
            tp = []
            self.trap_if(
                tp, f"({idx2v} < 0) | ({idx2v} >= {tmp}_0)")
            lines += [pad + l for l in tp]
            val = e
            if op != "=":
                cur_pre = []
                cur = self.vec_select(cur_pre, tmp, idx2v, t[2])
                lines += [pad + l for l in cur_pre]
                bop = COMPOUND_EXPAND.get(op, op[:-1])
                val = f"({cur}) {bop} ({e})"
            valv = self.fresh()
            lines.append(f"{pad}let {valv} = {val}")
            for i in range(NEST_OUTER_CAP):
                off = 1 + i * width
                for jj in range(NEST_INNER_CAP):
                    lines.append(
                        f"{pad}if ({idxv} == {i}) & "
                        f"({idx2v} == {jj}) {{")
                    lines.append(
                        f"{pad} {base}_{off + 1 + jj} = "
                        f"{valv} + 0")
                    lines.append(f"{pad}}}")
            return lines
        # v[i].push(e) / pop() / clear() with write-back
        if kind != "vecvec":
            raise Rt2Sa3Error(
                "NestedMethodUnsupported", t[2],
                "inner method write only on Vec<Vec<..>>")
        self.next()  # .
        meth = self.next()[1]
        self.expect("(")
        pre = []
        e = None
        if meth == "push":
            e = self.expr(pre)
            self.check_scalar_text(e, t[2])
        self.expect(")"); self.expect(";")
        lines += [pad + l for l in pre]
        lines += trap_oob()
        if meth == "clear":
            for i in range(NEST_OUTER_CAP):
                off = 1 + i * width
                lines.append(f"{pad}if {idxv} == {i} {{")
                lines.append(f"{pad} {base}_{off} = 0")
                lines.append(f"{pad}}}")
            return lines
        if meth == "pop":
            for i in range(NEST_OUTER_CAP):
                off = 1 + i * width
                lines.append(f"{pad}if {idxv} == {i} {{")
                lines.append(f"{pad} if {base}_{off} > 0 {{")
                lines.append(
                    f"{pad}  {base}_{off} = {base}_{off} - 1")
                lines.append(f"{pad} }}")
                lines.append(f"{pad}}}")
            return lines
        # inner push: inner len snapshot, cap trap, then store
        sel_pre = []
        tmp = self.nested_index_temp(
            sel_pre, base, kind, idxv, t[2])
        lines += [pad + l for l in sel_pre]
        tp = []
        self.trap_if(tp, f"{tmp}_0 >= {NEST_INNER_CAP}")
        lines += [pad + l for l in tp]
        valv = self.fresh()
        lines.append(f"{pad}let {valv} = ({e}) + 0")
        for i in range(NEST_OUTER_CAP):
            off = 1 + i * width
            for jj in range(NEST_INNER_CAP):
                lines.append(
                    f"{pad}if ({idxv} == {i}) & "
                    f"({tmp}_0 == {jj}) {{")
                lines.append(
                    f"{pad} {base}_{off + 1 + jj} = {valv} + 0")
                lines.append(f"{pad}}}")
            lines.append(f"{pad}if {idxv} == {i} {{")
            lines.append(
                f"{pad} {base}_{off} = {base}_{off} + 1")
            lines.append(f"{pad}}}")
        return lines

    def nested_for(self, indent, pad, t, name, mut, pat):
        """for inner in v / &v / v.iter() / vec![vec![..]] and
        for o in w (vecopt): snapshot copy, per-iteration inner
        Vec / Option binding. Returns lines or None."""
        save = self.i
        amp = bool(self.accept("&"))
        cand = False
        kind = None
        if self.peek()[0] == "ID":
            _b, kind = self.lookup_nested_var(self.peek()[1])
            if _b is not None and kind in ("vecvec", "vecopt"):
                nxt = self.peek(1)
                if nxt[0] == "{":
                    cand = True
                elif nxt[0] == "." and \
                        self.peek(2)[0] == "ID" and \
                        self.peek(2)[1] in ("iter", "into_iter") \
                        and self.peek(3)[0] == "(" and \
                        self.peek(4)[0] == ")" and \
                        self.peek(5)[0] == "{":
                    cand = True
        if not cand and not amp and \
                self._nested_macro_elem_kind() is not None:
            end = self._match_bracket(self.i + 2) + 1
            if self.toks[end][0] == "{":
                cand = True
                kind = self._nested_macro_elem_kind()
        if not cand and not amp:
            ahead = self.agg_call_ahead()
            if ahead is not None and \
                    ahead[0][0] in ("vecvec", "vecopt") and \
                    self.toks[ahead[1]][0] == "{":
                cand = True
                kind = ahead[0][0]
        if not cand:
            self.i = save
            return None
        if pat is not None:
            raise Rt2Sa3Error(
                "ForPatternUnsupported", t[2],
                "(k, v) pattern only over a HashMap")
        pre = []
        if self.peek()[0] == "ID" and \
                self.lookup_nested_var(self.peek()[1])[0]:
            src = self.next()
            self._nested_capture_check(src[1], src[2])
            base0, kind = self.lookup_nested_var(src[1])
            if self.peek()[0] == ".":
                self.next(); self.next()  # . iter
                self.expect("("); self.expect(")")
            slots = [f"{base0}_{i}" for i in
                     range(NESTED_SLOTS[kind])]
        else:
            _k, slots = self.agg_value_elems(
                pre, (kind, "i64"), t[2], "for")
        snap = self.fresh().replace("__rt_t", "__rt_u")
        self.nested[snap] = kind
        self.agg_mut[snap] = False
        head = [pad + l for l in pre] + \
            [f"{pad}let {snap}_{i} = ({v}) + 0"
             for i, v in enumerate(slots)]
        counter = self.fresh()
        head.append(f"{pad}let mut {counter} = 0")
        bind = self.fresh().replace("__rt_t", "__rt_u")
        if kind == "vecvec":
            self.vecs[bind] = VEC_CAP
            bind_w = VEC_SLOTS
            width = 1 + NEST_INNER_CAP
            cap = NEST_OUTER_CAP
        else:
            self.payloads[bind] = ("Option", 2)
            bind_w = 2
            width = 2
            cap = VECOPT_CAP
        self.agg_mut[bind] = mut

        def inc_nested(ind, counter=counter):
            return [" " * ind + f"{counter} += 1"]

        seed = {}
        if name != "_":
            seed[name] = (bind, "for_mut" if mut
                          else "for_immut")
        self.ctx.append({"kind": "for", "inc": inc_nested})
        body = self.block(indent + 1, seed=seed)
        self.ctx.pop()
        if name != "_":
            self.expired_for.add(name)
        lines = head + [f"{pad}while {counter} < {snap}_0 {{"]
        if name != "_":
            for w in range(bind_w):
                lines.append(f"{pad} let mut {bind}_{w} = 0")
            for i in range(cap):
                off = 1 + i * width
                lines.append(f"{pad} if {counter} == {i} {{")
                for w in range(width):
                    lines.append(
                        f"{pad}  {bind}_{w} = "
                        f"{snap}_{off + w} + 0")
                lines.append(f"{pad} }}")
        lines += body
        last = body[-1] if body else ""
        if not (last.startswith(" " * (indent + 1)) and
                not last[indent + 1:indent + 2].isspace() and
                last.strip().split(" ")[0] in
                ("break", "continue", "return")):
            lines += inc_nested(indent + 1)
        lines.append(f"{pad}}}")
        return lines


    # ---------- batch6 fam-cont-a: HashMap/HashSet flat cap16
    # Slot layout base_0 = len, entry i at occ=base_{1+3i},
    # key=base_{2+3i}, val=base_{3+3i} (set val slots stay 0).
    # Every scan is gated on occ, so removed/cleared entries are
    # unreachable. A 17th distinct key traps div-by-zero BEFORE
    # mutating; updating an existing key at cap succeeds. Index
    # read of an absent key traps. Never a silent drop/default.
    @staticmethod
    def _cont_slots(i):
        return 1 + 3 * i, 2 + 3 * i, 3 + 3 * i

    def declare_cont(self, name, line, kind, mut):
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        base = self.fresh().replace("__rt_t", "__rt_u")
        if self.scopes:
            self.scopes[-1][name] = base
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(base)
        if self.binding_kinds:
            self.binding_kinds[-1][name] = "plain"
        self.env_stack[-1][name] = None
        self.conts[base] = kind
        if kind == "vecdeque":
            self.vecs[base] = VEC_CAP  # layout registry only
        self.agg_mut[base] = mut
        return base

    def lookup_cont_var(self, name):
        emitted = self.lookup_local(name)
        if emitted is not None and emitted in self.conts:
            return emitted, self.conts[emitted]
        return None, None

    def cont_of_text(self, text):
        core = text.strip().strip("()")
        return self.conts.get(core)

    def check_cont_mut(self, base, line, what):
        if not self.agg_mut.get(base, False):
            raise Rt2Sa3Error(
                "ImmutableAssign", line,
                f"{what} needs a let mut "
                f"{CONT_PREFIX[self.conts[base]]} binding")

    # batch8 fam-std: ctor name -> (default kind, allowed path
    # prefixes). Unannotated BTreeMap::new() defaults to the
    # String-key kind (the demos shape); an annotation/turbofish
    # picks the i64-key kind, and a wrong-key insert is loud.
    STD_CTOR = {
        "HashMap": ("hashmap", ([], ["std", "collections"],
                                ["collections"])),
        "HashSet": ("hashset", ([], ["std", "collections"],
                                ["collections"])),
        "BTreeMap": ("btreestr", ([], ["std", "collections"],
                                  ["collections"])),
        "VecDeque": ("vecdeque", ([], ["std", "collections"],
                                  ["collections"])),
        "Duration": ("duration", ([], ["std", "time"],
                                  ["core", "time"], ["time"])),
        "Path": ("path", ([], ["std", "path"], ["path"])),
        "PathBuf": ("pathbuf", ([], ["std", "path"], ["path"])),
    }

    @staticmethod
    def _cont_compat(want, got):
        return want is None or want == got or \
            (want == "path" and got == "pathbuf")

    @staticmethod
    def _cont_ahead_compat(want, got):
        # ahead-scan only: btree/path pairs claim the position so
        # the mismatch reject names the right family
        return want is None or want == got or \
            {want, got} <= {"btreemap", "btreestr"} or \
            {want, got} <= {"path", "pathbuf"}

    def cont_ctor_ahead(self):
        """At a std flat-kind ctor (HashMap/HashSet/BTreeMap/
        VecDeque/Duration/Path/PathBuf assoc, incl. std:: paths
        and turbofish)? Returns (kind, assoc name) or None."""
        toks, i = self.toks, self.i
        if toks[i][0] != "ID" or self.lookup_local(toks[i][1]):
            return None
        segs = [toks[i][1]]
        j = i
        while toks[j + 1][0] == "::" and toks[j + 2][0] == "ID":
            segs.append(toks[j + 2][1]); j += 2
        if len(segs) >= 2 and segs[-2] in self.STD_CTOR and \
                self.cont_builtin[segs[-2]]:
            kind, prefixes = self.STD_CTOR[segs[-2]]
            if segs[:-2] not in prefixes:
                return None
            return kind, segs[-1]
        # Name::<args>::assoc() turbofish (containers only,
        # bare or std::collections:: prefixed)
        if segs[-1] in self.STD_CTOR and \
                self.cont_builtin[segs[-1]] and \
                segs[:-1] in self.STD_CTOR[segs[-1]][1] and \
                toks[j + 1][0] == "::" and toks[j + 2][0] == "<" and \
                segs[-1] in ("HashMap", "HashSet", "BTreeMap",
                             "VecDeque"):
            k = self._match_angle(j + 2) + 1
            if toks[k][0] == "::" and toks[k + 1][0] == "ID":
                kind = self.STD_CTOR[segs[-1]][0]
                if segs[-1] == "BTreeMap" and \
                        toks[j + 3][1] == "i64":
                    kind = "btreemap"
                return kind, toks[k + 1][1]
        return None

    def cont_agg_method_ahead(self):
        """At var.clone() / duration saturating_*/min/max/mul/div
        / path to_path_buf() (aggregate-valued method)? Returns
        (base, kind, meth) or None."""
        t = self.peek()
        if t[0] != "ID":
            return None
        base, kind = self.lookup_cont_var(t[1])
        if base is None or self.peek(1)[0] != "." or \
                self.peek(2)[0] != "ID" or self.peek(3)[0] != "(":
            return None
        meth = self.peek(2)[1]
        if meth == "clone" or \
                (kind == "duration" and meth in (
                    "saturating_add", "saturating_sub", "min",
                    "max", "mul", "div")) or \
                (kind in ("path", "pathbuf") and meth in (
                    "to_path_buf", "to_owned")):
            return base, kind, meth
        return None

    def cont_value_ahead(self, kind=None):
        """Cursor at a cont value (ctor / cont var / agg-method /
        call to a cont-returning fn)? Only consulted in cont
        contexts."""
        t = self.peek()
        if t[0] == "&":
            # &Path / &Duration flat-copy argument form
            save = self.i
            self.i += 1
            self.accept("ID", "mut")
            ok = self.cont_value_ahead(kind)
            self.i = save
            return ok
        ctor = self.cont_ctor_ahead()
        if ctor is not None:
            return self._cont_ahead_compat(kind, ctor[0])
        agg_m = self.cont_agg_method_ahead()
        if agg_m is not None:
            got = "pathbuf" if agg_m[2] in ("to_path_buf",
                                            "to_owned") \
                else agg_m[1]
            return self._cont_ahead_compat(kind, got)
        if t[0] == "ID":
            _base, vkind = self.lookup_cont_var(t[1])
            if vkind is not None and \
                    self.peek(1)[0] in (";", ",", ")", "}", "]",
                                        "{") or \
                    (vkind == "duration" and
                     self.peek(1)[0] in ("+", "-", "*", "/",
                                         "<", "<=", ">", ">=",
                                         "==", "!=")) or \
                    (vkind in ("path", "pathbuf") and
                     self.peek(1)[0] in ("==", "!=")) or \
                    (self.peek(1)[0] == "." and
                     self.peek(2)[0] == "ID" and
                     self.peek(2)[1] in (
                         "clone", "to_path_buf", "to_owned",
                         "join", "saturating_add",
                         "saturating_sub", "min", "max",
                         "mul", "div")):
                return self._cont_ahead_compat(kind, vkind)
            rk = self.fn_ret.get(t[1])
            if rk is not None and rk[0] in CONT_PREFIX and \
                    self.peek(1)[0] == "(" and \
                    self.lookup_local(t[1]) is None:
                return self._cont_ahead_compat(kind, rk[0])
        if t[0] == "(":
            save = self.i
            self.i += 1
            ok = self.cont_value_ahead(kind)
            self.i = save
            return ok
        return False

    def cont_value_terminator(self, kind=None):
        """Token kind just past a whole cont value at the cursor,
        or None (mirrors vec_value_terminator)."""
        if not self.cont_value_ahead(kind):
            return None
        toks, i = self.toks, self.i
        t = toks[i]
        if t[0] == "&":
            save = self.i
            self.i += 1
            self.accept("ID", "mut")
            term = self.cont_value_terminator(kind)
            self.i = save
            return term
        if t[0] == "(":
            return toks[self._match_bracket(i) + 1][0]
        ctor = self.cont_ctor_ahead()
        if ctor is not None:
            if ctor[1] in ("ZERO", "MAX"):
                j = i
                while toks[j + 1][0] == "::" and \
                        toks[j + 2][0] == "ID":
                    j += 2
                return toks[j + 1][0]
            j = i
            while toks[j][0] != "(":
                j += 1
            return toks[self._match_bracket(j) + 1][0]
        if self.cont_agg_method_ahead() is not None:
            return toks[self._match_bracket(i + 3) + 1][0]
        if t[0] == "ID" and self.lookup_cont_var(t[1])[0]:
            return toks[i + 1][0]
        if t[0] == "ID" and toks[i + 1][0] == "(":
            return toks[self._match_bracket(i + 1) + 1][0]
        return None

    def cont_ahead_kind(self):
        """Kind of the cont value at the cursor, or None."""
        ctor = self.cont_ctor_ahead()
        if ctor is not None:
            return ctor[0]
        agg_m = self.cont_agg_method_ahead()
        if agg_m is not None:
            return "pathbuf" if agg_m[2] in ("to_path_buf",
                                             "to_owned") \
                else agg_m[1]
        t = self.peek()
        if t[0] == "ID":
            _b, vkind = self.lookup_cont_var(t[1])
            if vkind is not None:
                return vkind
            rk = self.fn_ret.get(t[1])
            if rk is not None and rk[0] in CONT_PREFIX:
                return rk[0]
        return None

    def cont_value_slots(self, pre, line, what, want=None):
        """Parse a cont value (Duration +/-/*// chains included);
        return ((kind, "i64"), slots)."""
        kind, slots = self._cont_value_slots_atom(
            pre, line, what, want)
        kind, slots = self._cont_postfix_agg(
            pre, kind, slots, line, what, want)
        while kind[0] == "duration" and \
                self.peek()[0] in ("+", "-", "*", "/"):
            op = self.next()
            base = self.materialize_agg(pre, kind, slots)
            if op[0] in ("+", "-"):
                if not self.cont_value_ahead("duration"):
                    raise Rt2Sa3Error(
                        "DurationOpUnsupported", line,
                        f"Duration {op[0]} wants a Duration "
                        "operand")
                _k, rslots = self._cont_value_slots_atom(
                    pre, line, what, "duration")
                other = rslots[0]
                if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*",
                                    other):
                    tmp = self.fresh()
                    pre.append(f"let {tmp} = ({other}) + 0")
                    other = tmp
                res = self.fresh()
                pre.append(
                    f"let {res} = {base}_0 {op[0]} {other}")
                self.trap_if(pre, f"{res} < 0")
                slots = [res]
            else:
                e = self.expr(pre, 10)
                self.check_scalar_text(e, line)
                nv = self.fresh()
                pre.append(f"let {nv} = ({e}) + 0")
                self.trap_if(pre, f"{nv} < 0")
                res = self.fresh()
                if op[0] == "*":
                    pre.append(f"let {res} = {base}_0 * {nv}")
                    self.trap_if(
                        pre, f"({nv} > 0) & ({res} < 0)")
                else:
                    self.trap_if(pre, f"{nv} == 0")
                    pre.append(f"let {res} = {base}_0 / {nv}")
                slots = [res]
        return kind, slots

    def _cont_value_slots_atom(self, pre, line, what, want=None):
        t = self.peek()
        if t[0] == "&":
            self.next()
            mut = bool(self.accept("ID", "mut"))
            kind, slots = self._cont_value_slots_atom(
                pre, line, what, want)
            if mut and kind[0] == "path":
                raise Rt2Sa3Error("BorrowUnsupported", t[2],
                                  "&mut Path")
            return kind, slots
        if t[0] == "(":
            self.next()
            kind, slots = self.cont_value_slots(pre, line, what,
                                                want)
            if self.peek()[0] != ")":
                raise Rt2Sa3Error(
                    CONT_PREFIX[kind[0]] + "ValueUnsupported",
                    self.peek()[2],
                    "container inside a tuple/other aggregate")
            self.next()
            return kind, slots
        ctor = self.cont_ctor_ahead()
        if ctor is not None:
            kind, slots = self.cont_ctor_slots(pre, ctor, want)
            if not self._cont_compat(want, kind[0]):
                raise Rt2Sa3Error(
                    CONT_PREFIX[want] + "TypeMismatch", line,
                    f"{what}: {self.agg_kind_name(kind)} vs "
                    f"{CONT_PREFIX[want]}")
            return kind, slots
        agg_m = self.cont_agg_method_ahead()
        if agg_m is not None:
            base, vkind, meth = agg_m
            if self.closure_stack and \
                    self.scope_index(t[1]) < \
                    self.closure_stack[-1]["scope_depth"]:
                raise Rt2Sa3Error(
                    "ClosureCaptureUnsupported", t[2],
                    f"{t[1]}: {CONT_PREFIX[vkind]} capture "
                    "not modelled")
            self.next(); self.next()
            meth_tok = self.next()
            kind, slots = self._cont_agg_method_slots(
                pre, base, vkind, meth_tok)
            if not self._cont_compat(want, kind[0]):
                raise Rt2Sa3Error(
                    CONT_PREFIX[want] + "TypeMismatch", line,
                    f"{what}: {self.agg_kind_name(kind)} vs "
                    f"{CONT_PREFIX[want]}")
            return kind, slots
        if t[0] == "ID":
            base, vkind = self.lookup_cont_var(t[1])
            if base is not None:
                if not self._cont_compat(want, vkind):
                    raise Rt2Sa3Error(
                        CONT_PREFIX[want] + "TypeMismatch", line,
                        f"{what}: {CONT_PREFIX[vkind]} vs "
                        f"{CONT_PREFIX[want]}")
                if self.closure_stack and \
                        self.scope_index(t[1]) < \
                        self.closure_stack[-1]["scope_depth"]:
                    raise Rt2Sa3Error(
                        "ClosureCaptureUnsupported", t[2],
                        f"{t[1]}: {CONT_PREFIX[vkind]} capture "
                        "not modelled")
                self.next()
                return (vkind, "i64"), \
                    [f"{base}_{i}"
                     for i in range(STD_SLOTS[vkind])]
            rk = self.fn_ret.get(t[1])
            if rk is not None and rk[0] in CONT_PREFIX and \
                    self.peek(1)[0] == "(" and \
                    self.lookup_local(t[1]) is None:
                return self.agg_value_elems(
                    pre, (want, "i64") if want else rk, line, what)
        raise Rt2Sa3Error(
            (CONT_PREFIX[want] if want else "HashMap") +
            "ValueUnsupported", t[2],
            f"{what}: expected a std container/Duration/Path "
            "ctor, variable, clone or returning call")

    def _cont_postfix_agg(self, pre, kind, slots, line, what,
                          want):
        """After a cont atom: .join()/.to_path_buf()/.clone()/
        saturating_* chains on the value (ctor temp or var)."""
        while self.peek()[0] == "." and \
                self.peek(1)[0] == "ID" and \
                self.peek(2)[0] == "(" and \
                self.peek(1)[1] in (
                    "clone", "to_path_buf", "to_owned", "join",
                    "saturating_add", "saturating_sub", "min",
                    "max", "mul", "div"):
            base = self.materialize_agg(pre, kind, slots)
            self.next()  # .
            meth = self.next()
            text = self.cont_method(pre, base, kind[0], meth)
            kind = (self.conts[text], "i64")
            slots = [f"{text}_{i}"
                     for i in range(STD_SLOTS[kind[0]])]
            if not self._cont_compat(want, kind[0]):
                raise Rt2Sa3Error(
                    CONT_PREFIX[want] + "TypeMismatch", line,
                    f"{what}: {self.agg_kind_name(kind)} vs "
                    f"{CONT_PREFIX[want]}")
        return kind, slots

    def cont_ctor_slots(self, pre, ctor, want=None):
        kind, assoc = ctor
        line = self.peek()[2]
        prefix = CONT_PREFIX[kind]
        turbo = False
        # consume path segments / turbofish up to the assoc name
        while True:
            seg = self.next()
            if seg[1] == assoc and self.peek()[0] in ("(", ";",
                                                      ",", ")",
                                                      "}", "."):
                break
            if self.peek()[0] == "::" and self.peek(1)[0] == "<":
                turbo = True
                self.next(); self.next()  # :: <
                args = []
                while True:
                    at = self.peek()
                    k, _v = self.ty()
                    args.append((at, k))
                    if not self.accept(","):
                        break
                self.expect_gt()
                kind = self._cont_turbo_kind(kind, prefix, args,
                                             line)
                prefix = CONT_PREFIX[kind]
                self.expect("::")
                continue
            self.expect("::")
        if not turbo and kind in ("btreemap", "btreestr") and \
                want in ("btreemap", "btreestr"):
            kind = want  # annotation picks the key kind
            prefix = CONT_PREFIX[kind]
        if kind == "duration":
            return self._duration_ctor(pre, assoc, line)
        if kind in ("path", "pathbuf"):
            return self._path_ctor(pre, kind, assoc, line)
        if assoc in ("new", "default"):
            self.expect("("); self.expect(")")
            return (kind, "i64"), ["0"] * STD_SLOTS[kind]
        if assoc == "with_capacity":
            if kind in ("btreemap", "btreestr"):
                raise Rt2Sa3Error(
                    "BTreeMapMethodUnsupported", line,
                    "BTreeMap has no with_capacity")
            self.expect("(")
            e = self.expr(pre)
            self.check_scalar_text(e, line)
            self.expect(")")
            cap = VEC_CAP if kind == "vecdeque" else CONT_CAP
            nv = self.fresh()
            pre.append(f"let {nv} = ({e}) + 0")
            self.trap_if(pre, f"({nv} < 0) | ({nv} > {cap})")
            return (kind, "i64"), ["0"] * STD_SLOTS[kind]
        if assoc == "from" and kind == "vecdeque":
            self.expect("(")
            if self.peek()[0] == "[":
                elems = self.agg_elems(pre, "array", line)
                self.expect(")")
                if len(elems) > VEC_CAP:
                    raise Rt2Sa3Error(
                        "VecDequeCapExceeded", line,
                        f"from array of {len(elems)} past cap "
                        f"{VEC_CAP}")
                slots = [str(len(elems))] + elems + \
                    ["0"] * (VEC_CAP - len(elems))
                return (kind, "i64"), slots
            if self.at_kw("vec") and self.peek(1)[0] == "!":
                slots = self.vec_macro_slots(pre, line)
                self.expect(")")
                return (kind, "i64"), slots
            _k, slots = self.cont_value_slots(
                pre, line, "VecDeque::from", want="vecdeque")
            self.expect(")")
            return (kind, "i64"), slots
        raise Rt2Sa3Error(prefix + "MethodUnsupported", line,
                          f"{prefix}::{assoc}")

    def _cont_turbo_kind(self, kind, prefix, args, line):
        """Validate turbofish type args; return the kind."""
        if kind in ("hashmap", "btreemap", "btreestr"):
            if len(args) != 2:
                raise Rt2Sa3Error(
                    prefix + "TypeUnsupported", line,
                    f"{prefix}::<...> wants 2 type args "
                    "(hasher arg not modelled)")
            (kat, kk), (vat, vk) = args
            if kind == "hashmap":
                if kk != "scalar" or kat[1] != "i64":
                    raise Rt2Sa3Error(
                        "HashMapKeyTypeUnsupported", kat[2],
                        f"HashMap<{kat[1]}...>: only i64 keys "
                        "in this prototype")
            elif kat[1] == "String" and kk == "string":
                kind = "btreestr"
            elif kat[1] == "i64" and kk == "scalar":
                kind = "btreemap"
            else:
                raise Rt2Sa3Error(
                    "BTreeMapKeyTypeUnsupported", kat[2],
                    f"BTreeMap<{kat[1]}...>: only String/i64 "
                    "keys in this prototype")
            if vk != "scalar" or vat[1] != "i64":
                raise Rt2Sa3Error(
                    prefix + "ValueTypeUnsupported", vat[2],
                    f"{prefix}<..., {vat[1]}>: only i64 values "
                    "in this prototype")
            return kind
        if len(args) != 1:
            raise Rt2Sa3Error(
                prefix + "TypeUnsupported", line,
                f"{prefix}::<...> wants 1 type arg "
                "(hasher arg not modelled)")
        at, k = args[0]
        if kind == "hashset":
            if k != "scalar" or at[1] != "i64":
                raise Rt2Sa3Error(
                    "HashSetElemTypeUnsupported", at[2],
                    f"HashSet<{at[1]}>: only i64 in this "
                    "prototype")
        elif k != "scalar" or at[1] not in TYPES:
            raise Rt2Sa3Error(
                "VecDequeElemTypeUnsupported", at[2],
                f"VecDeque<{at[1]}>: only scalar elements "
                "in this prototype")
        return kind

    def _duration_ctor(self, pre, assoc, line):
        """Duration slot = nanoseconds in one i64. Ctor inputs
        that would overflow that slot trap before any value
        exists -- never a silent wrap."""
        if assoc in ("ZERO", "MAX"):
            if self.peek()[0] == "(":
                raise Rt2Sa3Error(
                    "DurationMethodUnsupported", line,
                    f"Duration::{assoc} is a const, not a call")
            return ("duration", "i64"), \
                ["0" if assoc == "ZERO" else str(I64_MAX)]
        if assoc == "default":
            self.expect("("); self.expect(")")
            return ("duration", "i64"), ["0"]
        units = {"from_secs": (1000000000, 9223372036),
                 "from_millis": (1000000, 9223372036854),
                 "from_micros": (1000, 9223372036854775),
                 "from_nanos": (1, None)}
        if assoc in units:
            mult, bound = units[assoc]
            self.expect("(")
            e = self.expr(pre)
            self.check_scalar_text(e, line)
            self.expect(")")
            nv = self.fresh()
            pre.append(f"let {nv} = ({e}) + 0")
            cond = f"{nv} < 0" if bound is None else \
                f"({nv} < 0) | ({nv} > {bound})"
            self.trap_if(pre, cond)
            slot = nv if mult == 1 else f"({nv} * {mult})"
            return ("duration", "i64"), [slot]
        if assoc == "new":
            self.expect("(")
            e = self.expr(pre)
            self.check_scalar_text(e, line)
            self.expect(",")
            e2 = self.expr(pre)
            self.check_scalar_text(e2, line)
            self.accept(",")
            self.expect(")")
            sv, nv, total = self.fresh(), self.fresh(), \
                self.fresh()
            pre.append(f"let {sv} = ({e}) + 0")
            pre.append(f"let {nv} = ({e2}) + 0")
            self.trap_if(
                pre, f"({sv} < 0) | ({sv} > 9223372036) | "
                     f"({nv} < 0)")
            pre.append(
                f"let {total} = {sv} * 1000000000 + {nv}")
            self.trap_if(pre, f"{total} < 0")
            return ("duration", "i64"), [total]
        raise Rt2Sa3Error("DurationMethodUnsupported", line,
                          f"Duration::{assoc}")

    def _path_ctor(self, pre, kind, assoc, line):
        if assoc == "new" and kind == "pathbuf":
            self.expect("("); self.expect(")")
            return (kind, "i64"), ["0"] * STR_SLOTS
        if assoc == "default" and kind == "pathbuf":
            self.expect("("); self.expect(")")
            return (kind, "i64"), ["0"] * STR_SLOTS
        if (assoc == "new" and kind == "path") or \
                (assoc == "from" and kind == "pathbuf"):
            self.expect("(")
            if self.cont_value_ahead() and \
                    self.peek()[0] == "ID" and \
                    self.lookup_cont_var(self.peek()[1])[1] in \
                    ("path", "pathbuf"):
                _k, slots = self.cont_value_slots(
                    pre, line, "PathBuf::from")
                self.expect(")")
                return (kind, "i64"), slots
            base = self.parse_string_expr(
                pre, "str", line,
                "Path::new" if kind == "path"
                else "PathBuf::from")
            self.expect(")")
            return (kind, "i64"), self.string_slots(base)
        raise Rt2Sa3Error(
            CONT_PREFIX[kind] + "MethodUnsupported", line,
            f"{CONT_PREFIX[kind]}::{assoc}")

    def _cont_key_arg(self, pre, line, borrow_ok):
        """Parse one scalar key/elem arg (optional & when the Rust
        signature takes &K); cursor is inside the parens."""
        if borrow_ok:
            self.accept("&")
        e = self.expr(pre)
        self.check_scalar_text(e, line)
        kv = self.fresh()
        pre.append(f"let {kv} = ({e}) + 0")
        return kv

    def cont_contains(self, pre, base, kv):
        res = self.fresh()
        pre.append(f"let mut {res} = 0")
        for i in range(CONT_CAP):
            occ, key, _val = self._cont_slots(i)
            pre.append(f"if {base}_{occ} != 0 {{")
            pre.append(f" if {base}_{key} == {kv} {{")
            pre.append(f"  {res} = 1")
            pre.append(" }")
            pre.append("}")
        return f"({res} + 0)"

    def cont_index_select(self, pre, base, key_text, line):
        """m[k] read: absent key traps div-by-zero (Rust panic),
        never a silent default."""
        kv = key_text
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", kv):
            kv = self.fresh()
            pre.append(f"let {kv} = {key_text}")
        res, ok = self.fresh(), self.fresh_flag()
        pre.append(f"let mut {res} = 0")
        pre.append(f"let mut {ok} = 0")
        for i in range(CONT_CAP):
            occ, key, val = self._cont_slots(i)
            pre.append(f"if {base}_{occ} != 0 {{")
            pre.append(f" if {base}_{key} == {kv} {{")
            pre.append(f"  {res} = {base}_{val} + 0")
            pre.append(f"  {ok} = 1")
            pre.append(" }")
            pre.append("}")
        self.trap_if(pre, f"{ok} == 0")
        return f"({res} + 0)"

    # ---- batch8: BTreeMap<String, i64> cap4 true store
    @staticmethod
    def _btstr_slots(i):
        occ = 1 + BTSTR_ENTRY * i
        return occ, occ + 1, occ + 1 + STR_SLOTS

    def _btstr_key_eq(self, pre, base, i, keybase):
        _occ, klen, _val = self._btstr_slots(i)
        lit = self.string_lits.get(keybase)
        if lit is not None:
            # literal key: only its own bytes compare (the
            # loop form below is for runtime keys; both exact)
            terms = [f"({base}_{klen} == {len(lit)})"] + [
                f"({base}_{klen + 1 + b} == {lit[b]})"
                for b in range(len(lit))]
            res = self.fresh()
            pre.append(f"let {res} = " + " & ".join(terms))
            return res
        res, idx = self.fresh(), self.fresh()
        pre.append(
            f"let mut {res} = ({base}_{klen} == {keybase}_0)")
        pre.append(f"let mut {idx} = 0")
        body = []
        ebyte, kbyte = self.fresh(), self.fresh()
        body.append(f"let mut {ebyte} = 0")
        for b in range(STR_CAP):
            body.append(f"if {idx} == {b} {{")
            body.append(
                f" {ebyte} = {base}_{klen + 1 + b} + 0")
            body.append("}")
        body.append(f"let mut {kbyte} = 0")
        for b in range(STR_CAP):
            body.append(f"if {idx} == {b} {{")
            body.append(f" {kbyte} = {keybase}_{b + 1} + 0")
            body.append("}")
        body.append(f"if {ebyte} != {kbyte} {{")
        body.append(f" {res} = 0")
        body.append("}")
        body.append(f"{idx} += 1")
        pre.append(f"while {idx} < {keybase}_0 {{")
        pre += [" " + l for l in body]
        pre.append("}")
        return res

    def _btstr_key_arg(self, pre, line):
        """String key arg inside parens: literal / &str / String
        var / String::from / to_string chain -- copied into the
        entry slots, never aliased. A bare &str insert key is
        accepted as an owned copy (demos shape)."""
        return self.parse_string_expr(pre, "str", line,
                                      "BTreeMap key")

    def _btstr_option_rest(self, pre, base, meth):
        """Cursor at '(' of get/insert/remove on a btreestr."""
        line = meth[2]
        if meth[1] in ("insert", "remove"):
            self.check_cont_mut(base, line, meth[1])
        self.expect("(")
        keybase = self._btstr_key_arg(pre, line)
        vv = None
        if meth[1] == "insert":
            if not self.accept(","):
                raise Rt2Sa3Error("CallArity", line,
                                  "insert wants (key, value)")
            e = self.expr(pre)
            self.check_scalar_text(e, line)
            vv = self.fresh()
            pre.append(f"let {vv} = ({e}) + 0")
        self.accept(",")
        self.expect(")")
        eqs = [self._btstr_key_eq(pre, base, i, keybase)
               for i in range(BTSTR_CAP)]
        tag, val = self.fresh(), self.fresh()
        pre.append(f"let mut {tag} = 0")
        pre.append(f"let mut {val} = 0")
        for i in range(BTSTR_CAP):
            occ, _klen, vslot = self._btstr_slots(i)
            pre.append(f"if {base}_{occ} != 0 {{")
            pre.append(f" if {eqs[i]} != 0 {{")
            pre.append(f"  {tag} = 1")
            pre.append(f"  {val} = {base}_{vslot} + 0")
            if meth[1] == "insert":
                pre.append(f"  {base}_{vslot} = {vv} + 0")
            elif meth[1] == "remove":
                pre.append(f"  {base}_{occ} = 0")
            pre.append(" }")
            pre.append("}")
        if meth[1] == "insert":
            trap = self.fresh()
            pre.append(f"if {tag} == 0 {{")
            pre.append(f" if {base}_0 >= {BTSTR_CAP} {{")
            pre.append(f"  let {trap} = 1 / 0")
            pre.append(" }")
            placed = self.fresh_flag()
            pre.append(f" let mut {placed} = 0")
            for i in range(BTSTR_CAP):
                occ, klen, vslot = self._btstr_slots(i)
                pre.append(f" if {base}_{occ} == 0 {{")
                pre.append(f"  if {placed} == 0 {{")
                pre.append(f"   {base}_{occ} = 1")
                for b in range(STR_SLOTS):
                    pre.append(
                        f"   {base}_{klen + b} = "
                        f"{keybase}_{b} + 0")
                pre.append(f"   {base}_{vslot} = {vv} + 0")
                pre.append(f"   {placed} = 1")
                pre.append("  }")
                pre.append(" }")
            pre.append(f" {base}_0 = {base}_0 + 1")
            pre.append("}")
        elif meth[1] == "remove":
            pre.append(f"if {tag} == 1 {{")
            pre.append(f" {base}_0 = {base}_0 - 1")
            pre.append("}")
        return [tag, val]

    def _btstr_contains(self, pre, base, keybase):
        eqs = [self._btstr_key_eq(pre, base, i, keybase)
               for i in range(BTSTR_CAP)]
        res = self.fresh()
        pre.append(f"let mut {res} = 0")
        for i in range(BTSTR_CAP):
            occ, _k, _v = self._btstr_slots(i)
            pre.append(f"if {base}_{occ} != 0 {{")
            pre.append(f" if {eqs[i]} != 0 {{")
            pre.append(f"  {res} = 1")
            pre.append(" }")
            pre.append("}")
        return f"({res} + 0)"

    def _btstr_index_select(self, pre, base, keybase, line):
        eqs = [self._btstr_key_eq(pre, base, i, keybase)
               for i in range(BTSTR_CAP)]
        res, ok = self.fresh(), self.fresh_flag()
        pre.append(f"let mut {res} = 0")
        pre.append(f"let mut {ok} = 0")
        for i in range(BTSTR_CAP):
            occ, _k, vslot = self._btstr_slots(i)
            pre.append(f"if {base}_{occ} != 0 {{")
            pre.append(f" if {eqs[i]} != 0 {{")
            pre.append(f"  {res} = {base}_{vslot} + 0")
            pre.append(f"  {ok} = 1")
            pre.append(" }")
            pre.append("}")
        self.trap_if(pre, f"{ok} == 0")
        return f"({res} + 0)"

    # ---- batch8: VecDeque<scalar> cap16, in-order slots
    def _deque_push_lines(self, pre, base, meth):
        """Cursor at '(' of push_back/push_front/insert (unit,
        statement position). Over-cap traps before mutating."""
        line = meth[2]
        self.check_cont_mut(base, line, meth[1])
        self.expect("(")
        idxv = None
        if meth[1] == "insert":
            e = self.expr(pre)
            self.check_scalar_text(e, line)
            idxv = self.fresh()
            pre.append(f"let {idxv} = ({e}) + 0")
            self.expect(",")
        e = self.expr(pre)
        self.check_scalar_text(e, line)
        self.accept(",")
        self.expect(")")
        val = self.fresh()
        pre.append(f"let {val} = ({e}) + 0")
        if idxv is not None:
            self.trap_if(
                pre, f"({idxv} < 0) | ({idxv} > {base}_0)")
        self.trap_if(pre, f"{base}_0 >= {VEC_CAP}")
        if meth[1] == "push_back":
            for i in range(VEC_CAP):
                pre.append(f"if {base}_0 == {i} {{")
                pre.append(f" {base}_{i + 1} = {val} + 0")
                pre.append("}")
        elif meth[1] == "push_front":
            for i in range(VEC_CAP - 2, -1, -1):
                pre.append(f"if {base}_0 > {i} {{")
                pre.append(
                    f" {base}_{i + 2} = {base}_{i + 1} + 0")
                pre.append("}")
            pre.append(f"{base}_1 = {val} + 0")
        else:  # insert(idx, val): shift [idx..len] right
            for i in range(VEC_CAP - 2, -1, -1):
                pre.append(f"if {base}_0 > {i} {{")
                pre.append(f" if {idxv} <= {i} {{")
                pre.append(
                    f"  {base}_{i + 2} = {base}_{i + 1} + 0")
                pre.append(" }")
                pre.append("}")
            for i in range(VEC_CAP):
                pre.append(f"if {idxv} == {i} {{")
                pre.append(f" {base}_{i + 1} = {val} + 0")
                pre.append("}")
        pre.append(f"{base}_0 = {base}_0 + 1")

    def _deque_option_rest(self, pre, base, meth):
        """Cursor at '(' of pop_front/pop_back/front/back/get/
        remove on a VecDeque -> Option [tag, val] slots."""
        line = meth[2]
        if meth[1] in ("pop_front", "pop_back", "remove"):
            self.check_cont_mut(base, line, meth[1])
        self.expect("(")
        idxv = None
        if meth[1] in ("get", "remove"):
            e = self.expr(pre)
            self.check_scalar_text(e, line)
            idxv = self.fresh()
            pre.append(f"let {idxv} = ({e}) + 0")
            self.accept(",")
        self.expect(")")
        tag, val = self.fresh(), self.fresh()
        pre.append(f"let mut {tag} = 0")
        pre.append(f"let mut {val} = 0")
        if meth[1] in ("front", "pop_front"):
            pre.append(f"if {base}_0 > 0 {{")
            pre.append(f" {tag} = 1")
            pre.append(f" {val} = {base}_1 + 0")
            if meth[1] == "pop_front":
                for i in range(VEC_CAP - 1):
                    pre.append(f" if {base}_0 > {i + 1} {{")
                    pre.append(
                        f"  {base}_{i + 1} = {base}_{i + 2} + 0")
                    pre.append(" }")
                pre.append(f" {base}_0 = {base}_0 - 1")
            pre.append("}")
        elif meth[1] in ("back", "pop_back"):
            pre.append(f"if {base}_0 > 0 {{")
            pre.append(f" {tag} = 1")
            for i in range(VEC_CAP):
                pre.append(f" if {base}_0 == {i + 1} {{")
                pre.append(f"  {val} = {base}_{i + 1} + 0")
                pre.append(" }")
            if meth[1] == "pop_back":
                pre.append(f" {base}_0 = {base}_0 - 1")
            pre.append("}")
        else:  # get / remove(idx)
            for i in range(VEC_CAP):
                pre.append(f"if {idxv} == {i} {{")
                pre.append(f" if {i} < {base}_0 {{")
                pre.append(f"  {tag} = 1")
                pre.append(f"  {val} = {base}_{i + 1} + 0")
                pre.append(" }")
                pre.append("}")
            if meth[1] == "remove":
                pre.append(f"if {tag} == 1 {{")
                for i in range(VEC_CAP - 1):
                    pre.append(f" if {idxv} <= {i} {{")
                    pre.append(f"  if {base}_0 > {i + 1} {{")
                    pre.append(
                        f"   {base}_{i + 1} = {base}_{i + 2} + 0")
                    pre.append("  }")
                    pre.append(" }")
                pre.append(f" {base}_0 = {base}_0 - 1")
                pre.append("}")
        return [tag, val]

    # ---- batch8: Path/PathBuf push/join on the string slots
    def _path_push_lines(self, pre, base, argbase, line):
        """PathBuf::push semantics: an absolute component
        replaces, otherwise append with one '/' separator
        (none when empty or already slash-terminated). Cap
        traps inside append_string before mutating."""
        is_abs, empty, slash = (self.fresh(), self.fresh(),
                                self.fresh())
        pre.append(
            f"let {is_abs} = ({argbase}_0 > 0) & "
            f"({argbase}_1 == 47)")
        pre.append(f"let {empty} = {base}_0 == 0")
        last_idx = self.fresh()
        pre.append(f"let {last_idx} = {base}_0 - 1")
        last = self.select_byte(pre, base, last_idx)
        pre.append(
            f"let {slash} = ({base}_0 > 0) & ({last} == 47)")
        replace = [f"{base}_{i} = {argbase}_{i} + 0"
                   for i in range(STR_SLOTS)]
        plain = []
        self.append_string(plain, base, argbase, line)
        joined = []
        self.push_char(joined, base, "47", line)
        self.append_string(joined, base, argbase, line)
        pre.append(f"if {is_abs} != 0 {{")
        pre += [" " + l for l in replace]
        pre.append("} else {")
        pre.append(f" if ({empty} != 0) | ({slash} != 0) {{")
        pre += ["  " + l for l in plain]
        pre.append(" } else {")
        pre += ["  " + l for l in joined]
        pre.append(" }")
        pre.append("}")

    def _cont_agg_method_slots(self, pre, base, kind, meth):
        """Cursor at '(' of an aggregate-valued cont method;
        return ((kind, "i64"), slots)."""
        line = meth[2]
        if meth[1] == "clone":
            self.expect("("); self.expect(")")
            return (kind, "i64"), \
                [f"{base}_{i}" for i in range(STD_SLOTS[kind])]
        if meth[1] in ("to_path_buf", "to_owned"):
            self.expect("("); self.expect(")")
            return ("pathbuf", "i64"), \
                [f"{base}_{i}" for i in range(STR_SLOTS)]
        # Duration saturating_add/sub, min/max, mul/div
        self.expect("(")
        if meth[1] in ("mul", "div"):
            e = self.expr(pre)
            self.check_scalar_text(e, line)
            self.accept(",")
            self.expect(")")
            nv = self.fresh()
            pre.append(f"let {nv} = ({e}) + 0")
            self.trap_if(pre, f"{nv} < 0")
            res = self.fresh()
            if meth[1] == "mul":
                pre.append(f"let {res} = {base}_0 * {nv}")
                self.trap_if(
                    pre, f"({nv} > 0) & ({res} < 0)")
            else:
                self.trap_if(pre, f"{nv} == 0")
                pre.append(f"let {res} = {base}_0 / {nv}")
            return ("duration", "i64"), [res]
        _k, slots = self.cont_value_slots(
            pre, line, meth[1], want="duration")
        self.accept(",")
        self.expect(")")
        other = slots[0]
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", other):
            tmp = self.fresh()
            pre.append(f"let {tmp} = ({other}) + 0")
            other = tmp
        res = self.fresh()
        pre.append(f"let mut {res} = {base}_0 + 0")
        if meth[1] == "saturating_add":
            pre.append(f"{res} = {base}_0 + {other}")
            pre.append(f"if {res} < 0 {{")
            pre.append(f" {res} = {I64_MAX}")
            pre.append("}")
        elif meth[1] == "saturating_sub":
            pre.append(f"{res} = {base}_0 - {other}")
            pre.append(f"if {res} < 0 {{")
            pre.append(f" {res} = 0")
            pre.append("}")
        elif meth[1] == "min":
            pre.append(f"if {other} < {res} {{")
            pre.append(f" {res} = {other} + 0")
            pre.append("}")
        else:  # max
            pre.append(f"if {other} > {res} {{")
            pre.append(f" {res} = {other} + 0")
            pre.append("}")
        return ("duration", "i64"), [res]

    def cont_option_ahead(self):
        """At an Option-valued cont method (map get/insert/
        remove, deque pop/front/back/get/remove)? Token scan."""
        t = self.peek()
        if t[0] != "ID" or self.peek(1)[0] != "." or \
                self.peek(2)[0] != "ID" or self.peek(3)[0] != "(":
            return False
        _base, kind = self.lookup_cont_var(t[1])
        meth = self.peek(2)[1]
        if kind in ("hashmap", "btreemap", "btreestr"):
            return meth in ("get", "insert", "remove")
        if kind == "vecdeque":
            return meth in ("pop_front", "pop_back", "front",
                            "back", "get", "remove")
        return False

    def cont_option_slots(self, pre):
        """Parse an Option-valued cont method -> [tag, val]."""
        name = self.next()
        base, kind = self.lookup_cont_var(name[1])
        self.next()  # .
        meth = self.next()
        if kind == "btreestr":
            return self._btstr_option_rest(pre, base, meth)
        if kind == "vecdeque":
            return self._deque_option_rest(pre, base, meth)
        return self._cont_option_rest(pre, base, meth)

    def _cont_option_rest(self, pre, base, meth):
        """Cursor at '(' of get/insert/remove on an i64-key map
        base (HashMap / BTreeMap<i64, i64>)."""
        line = meth[2]
        if meth[1] in ("insert", "remove"):
            self.check_cont_mut(base, line, meth[1])
        self.expect("(")
        kv = self._cont_key_arg(pre, line,
                                borrow_ok=meth[1] != "insert")
        vv = None
        if meth[1] == "insert":
            if not self.accept(","):
                raise Rt2Sa3Error("CallArity", line,
                                  "insert wants (key, value)")
            e = self.expr(pre)
            self.check_scalar_text(e, line)
            vv = self.fresh()
            pre.append(f"let {vv} = ({e}) + 0")
        self.accept(",")
        self.expect(")")
        tag, val = self.fresh(), self.fresh()
        pre.append(f"let mut {tag} = 0")
        pre.append(f"let mut {val} = 0")
        for i in range(CONT_CAP):
            occ, key, vslot = self._cont_slots(i)
            pre.append(f"if {base}_{occ} != 0 {{")
            pre.append(f" if {base}_{key} == {kv} {{")
            pre.append(f"  {tag} = 1")
            pre.append(f"  {val} = {base}_{vslot} + 0")
            if meth[1] == "insert":
                pre.append(f"  {base}_{vslot} = {vv} + 0")
            elif meth[1] == "remove":
                pre.append(f"  {base}_{occ} = 0")
                pre.append(f"  {base}_{key} = 0")
                pre.append(f"  {base}_{vslot} = 0")
            pre.append(" }")
            pre.append("}")
        if meth[1] == "insert":
            # new key past cap traps BEFORE any store to a fresh
            # slot (existing-key update above already landed and
            # is the whole operation in that case)
            trap = self.fresh()
            pre.append(f"if {tag} == 0 {{")
            pre.append(f" if {base}_0 >= {CONT_CAP} {{")
            pre.append(f"  let {trap} = 1 / 0")
            pre.append(" }")
            placed = self.fresh_flag()
            pre.append(f" let mut {placed} = 0")
            for i in range(CONT_CAP):
                occ, key, vslot = self._cont_slots(i)
                pre.append(f" if {base}_{occ} == 0 {{")
                pre.append(f"  if {placed} == 0 {{")
                pre.append(f"   {base}_{occ} = 1")
                pre.append(f"   {base}_{key} = {kv} + 0")
                pre.append(f"   {base}_{vslot} = {vv} + 0")
                pre.append(f"   {placed} = 1")
                pre.append("  }")
                pre.append(" }")
            pre.append(f" {base}_0 = {base}_0 + 1")
            pre.append("}")
        elif meth[1] == "remove":
            pre.append(f"if {tag} == 1 {{")
            pre.append(f" {base}_0 = {base}_0 - 1")
            pre.append("}")
        return [tag, val]

    def _cont_set_insert_remove(self, pre, base, meth):
        """s.insert(x)/s.remove(&x) -> bool text. Cursor at '('."""
        line = meth[2]
        self.check_cont_mut(base, line, meth[1])
        self.expect("(")
        kv = self._cont_key_arg(pre, line,
                                borrow_ok=meth[1] == "remove")
        self.accept(",")
        self.expect(")")
        found = self.fresh_flag()
        pre.append(f"let mut {found} = 0")
        for i in range(CONT_CAP):
            occ, key, _v = self._cont_slots(i)
            pre.append(f"if {base}_{occ} != 0 {{")
            pre.append(f" if {base}_{key} == {kv} {{")
            pre.append(f"  {found} = 1")
            if meth[1] == "remove":
                pre.append(f"  {base}_{occ} = 0")
                pre.append(f"  {base}_{key} = 0")
            pre.append(" }")
            pre.append("}")
        if meth[1] == "insert":
            trap = self.fresh()
            pre.append(f"if {found} == 0 {{")
            pre.append(f" if {base}_0 >= {CONT_CAP} {{")
            pre.append(f"  let {trap} = 1 / 0")
            pre.append(" }")
            placed = self.fresh_flag()
            pre.append(f" let mut {placed} = 0")
            for i in range(CONT_CAP):
                occ, key, _v = self._cont_slots(i)
                pre.append(f" if {base}_{occ} == 0 {{")
                pre.append(f"  if {placed} == 0 {{")
                pre.append(f"   {base}_{occ} = 1")
                pre.append(f"   {base}_{key} = {kv} + 0")
                pre.append(f"   {placed} = 1")
                pre.append("  }")
                pre.append(" }")
            pre.append(f" {base}_0 = {base}_0 + 1")
            pre.append("}")
            return f"({found} == 0)"
        pre.append(f"if {found} == 1 {{")
        pre.append(f" {base}_0 = {base}_0 - 1")
        pre.append("}")
        return f"({found} + 0)"

    def _option_temp(self, pre, slots, line, what):
        if "Option" not in self.builtins:
            raise Rt2Sa3Error(
                "MethodUnsupported", line,
                f"{what}: Option builtin shadowed")
        pbase = self.fresh().replace("__rt_t", "__rt_u")
        self.payloads[pbase] = ("Option", 2)
        self.agg_mut[pbase] = True
        pre.append(f"let mut {pbase}_0 = {slots[0]} + 0")
        pre.append(f"let mut {pbase}_1 = {slots[1]} + 0")
        return pbase

    def cont_method(self, pre, base, kind, f):
        """Scalar/Option/aggregate-valued std flat-kind methods
        in expression position. Unit mutators (clear, deque
        push_*/insert, PathBuf push) are statement-only (stmt
        intercepts) and reject here instead of faking a value.
        Option methods yield a payload temp so .unwrap() /
        .copied() chains and scalar use rejects as a payload."""
        meth, prefix = f[1], CONT_PREFIX[kind]
        if meth == "clone" or \
                (kind == "duration" and meth in (
                    "saturating_add", "saturating_sub", "min",
                    "max", "mul", "div")) or \
                (kind in ("path", "pathbuf") and meth in (
                    "to_path_buf", "to_owned")):
            k2, slots = self._cont_agg_method_slots(
                pre, base, kind, f)
            return self.materialize_agg(pre, k2, slots)
        if meth in ("len", "is_empty", "capacity") and \
                kind in ("hashmap", "hashset", "btreemap",
                         "btreestr", "vecdeque"):
            self.expect("("); self.expect(")")
            if meth == "len":
                return f"({base}_0 + 0)"
            if meth == "is_empty":
                return f"({base}_0 == 0)"
            return str(BTSTR_CAP if kind == "btreestr" else
                       VEC_CAP if kind == "vecdeque" else
                       CONT_CAP)
        if kind in ("hashmap", "btreemap") and \
                meth == "contains_key":
            self.expect("(")
            kv = self._cont_key_arg(pre, f[2], borrow_ok=True)
            self.accept(",")
            self.expect(")")
            return self.cont_contains(pre, base, kv)
        if kind == "btreestr" and meth == "contains_key":
            self.expect("(")
            keybase = self._btstr_key_arg(pre, f[2])
            self.accept(",")
            self.expect(")")
            return self._btstr_contains(pre, base, keybase)
        if kind == "hashset" and meth == "contains":
            self.expect("(")
            kv = self._cont_key_arg(pre, f[2], borrow_ok=True)
            self.accept(",")
            self.expect(")")
            return self.cont_contains(pre, base, kv)
        if kind == "vecdeque" and meth == "contains":
            self.expect("(")
            kv = self._cont_key_arg(pre, f[2], borrow_ok=True)
            self.accept(",")
            self.expect(")")
            res = self.fresh()
            pre.append(f"let mut {res} = 0")
            for i in range(VEC_CAP):
                pre.append(f"if {i} < {base}_0 {{")
                pre.append(f" if {base}_{i + 1} == {kv} {{")
                pre.append(f"  {res} = 1")
                pre.append(" }")
                pre.append("}")
            return f"({res} + 0)"
        if kind in ("hashmap", "btreemap", "btreestr") and \
                meth in ("get", "insert", "remove"):
            slots = self._btstr_option_rest(pre, base, f) \
                if kind == "btreestr" else \
                self._cont_option_rest(pre, base, f)
            return self._option_temp(pre, slots, f[2],
                                     f"{prefix}.{meth}")
        if kind == "hashset" and meth in ("insert", "remove"):
            return self._cont_set_insert_remove(pre, base, f)
        if kind == "vecdeque" and meth in (
                "pop_front", "pop_back", "front", "back",
                "get", "remove"):
            slots = self._deque_option_rest(pre, base, f)
            return self._option_temp(pre, slots, f[2],
                                     f"VecDeque.{meth}")
        if kind == "duration":
            return self._duration_method(pre, base, f)
        if kind in ("path", "pathbuf"):
            return self._path_method(pre, base, kind, f)
        if meth == "clear" or \
                (kind == "vecdeque" and meth in (
                    "push_back", "push_front", "insert")):
            raise Rt2Sa3Error(
                prefix + "MethodUnsupported", f[2],
                f"{meth} is a statement, not a value")
        raise Rt2Sa3Error("MethodUnsupported", f[2],
                          f"{prefix}.{meth}")

    def _duration_method(self, pre, base, f):
        meth = f[1]
        units = {"as_secs": 1000000000, "as_millis": 1000000,
                 "as_micros": 1000, "as_nanos": 1}
        if meth in units:
            self.expect("("); self.expect(")")
            d = units[meth]
            return f"({base}_0 + 0)" if d == 1 else \
                f"({base}_0 / {d})"
        if meth in ("subsec_millis", "subsec_micros",
                    "subsec_nanos"):
            self.expect("("); self.expect(")")
            d = {"subsec_millis": 1000000,
                 "subsec_micros": 1000,
                 "subsec_nanos": 1}[meth]
            return f"(({base}_0 % 1000000000) / {d})"
        if meth == "is_zero":
            self.expect("("); self.expect(")")
            return f"({base}_0 == 0)"
        if meth == "cmp":
            self.expect("(")
            self.accept("&")
            _k, slots = self.cont_value_slots(
                pre, f[2], "Duration::cmp", want="duration")
            self.accept(",")
            self.expect(")")
            other = slots[0]
            sign = self.fresh()
            pre.append(f"let mut {sign} = 0")
            pre.append(f"if {base}_0 < {other} {{")
            pre.append(f" {sign} = 0 - 1")
            pre.append("}")
            pre.append(f"if {base}_0 > {other} {{")
            pre.append(f" {sign} = 1")
            pre.append("}")
            return f"({sign} + 0)"
        if meth in ("checked_add", "checked_sub",
                    "checked_mul", "checked_div"):
            raise Rt2Sa3Error(
                "DurationMethodUnsupported", f[2],
                f"{meth} returns Option<Duration>, not "
                "modelled; use saturating_*")
        raise Rt2Sa3Error("MethodUnsupported", f[2],
                          f"Duration.{meth}")

    def _path_method(self, pre, base, kind, f):
        meth = f[1]
        if meth in ("is_absolute", "is_relative"):
            self.expect("("); self.expect(")")
            absolute = f"(({base}_0 > 0) & ({base}_1 == 47))"
            return absolute if meth == "is_absolute" else \
                f"({absolute} == 0)"
        if meth == "join":
            self.expect("(")
            if self.cont_value_ahead() and \
                    self.peek()[0] == "ID" and \
                    self.lookup_cont_var(self.peek()[1])[1] in \
                    ("path", "pathbuf"):
                _k, slots = self.cont_value_slots(
                    pre, f[2], "Path::join")
                argbase = self.materialize_agg(
                    pre, _k, slots)
            else:
                argbase = self.parse_string_expr(
                    pre, "str", f[2], "Path::join")
            self.accept(",")
            self.expect(")")
            tmp = self.materialize_agg(
                pre, ("pathbuf", "i64"),
                [f"{base}_{i}" for i in range(STR_SLOTS)])
            self._path_push_lines(pre, tmp, argbase, f[2])
            return tmp
        if meth == "push":
            raise Rt2Sa3Error(
                CONT_PREFIX[kind] + "MethodUnsupported", f[2],
                "push is a statement, not a value"
                if kind == "pathbuf" else
                "Path has no push; use PathBuf")
        # file_name/extension/parent/as_os_str/to_str/display/
        # exists/is_dir/is_file/metadata/components/... : the
        # component/fs surface is not modelled, never faked
        raise Rt2Sa3Error("MethodUnsupported", f[2],
                          f"{CONT_PREFIX[kind]}.{meth}")
    # ---------- batch6 fam-cont-b: &[i64] slice (read-only,
    # flat snapshot copy in Vec's 17 slots) + iterator chains
    def declare_slice(self, name, line, mut):
        base = self.declare_vec(name, line, mut)
        self.slices.add(base)
        return base

    def lookup_slice_var(self, name):
        emitted = self.lookup_local(name)
        if emitted is not None and emitted in self.slices:
            return emitted
        return None

    def _check_agg_capture(self, name, line, label):
        if self.closure_stack and \
                self.scope_index(name) < \
                self.closure_stack[-1]["scope_depth"]:
            raise Rt2Sa3Error(
                "ClosureCaptureUnsupported", line,
                f"{name}: {label} capture not modelled")

    def _slice_src(self, name):
        """(base, kind, n) for a vec/slice/array var, else None.
        kind vec/slice: elems base_1..; array: base_0.., len n."""
        base = self.lookup_vec_var(name)
        if base is not None and base in self.conts:
            return None  # VecDeque is not a slice source
        if base is not None:
            return base, "slice" if base in self.slices else "vec", \
                VEC_CAP
        abase, akind, n = self.lookup_agg(name)
        if akind == "array":
            return abase, "array", n
        return None

    def _slice_whole_slots(self, name, line):
        src = self._slice_src(name)
        if src is None:
            return None
        base, kind, n = src
        self._check_agg_capture(name, line, "slice source")
        if kind == "array":
            if n > VEC_CAP:
                raise Rt2Sa3Error(
                    "SliceCapExceeded", line,
                    f"array of {n} past slice cap {VEC_CAP}")
            return [str(n)] + [f"{base}_{i}" for i in range(n)] + \
                ["0"] * (VEC_CAP - n)
        return [f"{base}_{i}" for i in range(VEC_SLOTS)]

    def slice_value_end(self, i=None):
        """Token index just past a slice value form at i, or
        None: &v / &a / &s / &[..] / &vec![..] / &v[lo..hi] /
        v.as_slice() / a.as_slice() / slice var / (form)."""
        toks = self.toks
        i = self.i if i is None else i

        def tok(j):
            return toks[min(j, len(toks) - 1)]
        t = tok(i)
        if t[0] == "(":
            inner = self.slice_value_end(i + 1)
            if inner is not None and tok(inner)[0] == ")":
                return inner + 1
            return None
        if t[0] == "&":
            u = tok(i + 1)
            if u[0] == "[":
                return self._match_bracket(i + 1) + 1
            if u[0] == "ID" and u[1] == "vec" and \
                    tok(i + 2)[0] == "!" and tok(i + 3)[0] == "[":
                return self._match_bracket(i + 3) + 1
            if u[0] == "ID" and self._slice_src(u[1]) is not None:
                if tok(i + 2)[0] == "[":
                    # only a range subslice, not &v[idx]
                    j = i + 3
                    depth = 1
                    while j < len(toks):
                        k = toks[j][0]
                        if k == "[":
                            depth += 1
                        elif k == "]":
                            depth -= 1
                            if depth == 0:
                                break
                        elif depth == 1 and k in ("..", "..="):
                            return self._match_bracket(i + 2) + 1
                        j += 1
                    return None
                return i + 2
            return None
        if t[0] == "ID":
            if self.lookup_slice_var(t[1]) is not None:
                return i + 1
            src = self._slice_src(t[1])
            if src is not None and src[1] in ("vec", "array") and \
                    tok(i + 1)[0] == "." and \
                    tok(i + 2)[0] == "ID" and \
                    tok(i + 2)[1] == "as_slice" and \
                    tok(i + 3)[0] == "(" and tok(i + 4)[0] == ")":
                return i + 5
        return None

    def slice_value_ahead(self):
        return self.slice_value_end() is not None

    def slice_value_terminator(self):
        end = self.slice_value_end()
        if end is None:
            return None
        return self.toks[min(end, len(self.toks) - 1)][0]

    def slice_value_slots(self, pre, line, what):
        """Parse a &[i64] value at the cursor; return 17 slot
        texts (len first), snapshot copy. Side effects (bound
        exprs, subslice copy loop) hoist into pre."""
        t = self.peek()
        if t[0] == "(":
            self.next()
            slots = self.slice_value_slots(pre, line, what)
            if self.peek()[0] != ")":
                raise Rt2Sa3Error(
                    "SliceTypeMismatch", self.peek()[2],
                    f"{what}: expected &[i64] value")
            self.next()
            return slots
        if t[0] == "&":
            self.next()
            u = self.peek()
            if u[0] == "[":
                self.next()
                elems = []
                if self.peek()[0] != "]":
                    while True:
                        e = self.expr(pre)
                        self.check_scalar_text(e, line)
                        elems.append(e)
                        if not self.accept(","):
                            break
                        if self.peek()[0] == "]":
                            break
                self.expect("]")
                if len(elems) > VEC_CAP:
                    raise Rt2Sa3Error(
                        "SliceCapExceeded", line,
                        f"&[..] with {len(elems)} elems past "
                        f"fixed cap {VEC_CAP}")
                return [str(len(elems))] + elems + \
                    ["0"] * (VEC_CAP - len(elems))
            if u[0] == "ID" and u[1] == "vec" and \
                    self.peek(1)[0] == "!":
                return self.vec_macro_slots(pre, line)
            if u[0] == "ID" and \
                    self._slice_src(u[1]) is not None:
                self.next()
                if self.peek()[0] == "[":
                    return self._subslice_slots(pre, u, line)
                return self._slice_whole_slots(u[1], u[2])
            raise Rt2Sa3Error(
                "SliceTypeMismatch", u[2],
                f"{what}: &[i64] source must be a Vec/array/"
                "slice var, &[..] or &vec![..]")
        if t[0] == "ID":
            if self.lookup_slice_var(t[1]) is not None:
                self.next()
                return self._slice_whole_slots(t[1], t[2])
            src = self._slice_src(t[1])
            if src is not None and src[1] in ("vec", "array") and \
                    self.peek(1)[0] == "." and \
                    self.peek(2)[0] == "ID" and \
                    self.peek(2)[1] == "as_slice":
                self.next(); self.next(); self.next()
                self.expect("("); self.expect(")")
                return self._slice_whole_slots(t[1], t[2])
            if src is not None:
                raise Rt2Sa3Error(
                    "SliceTypeMismatch", t[2],
                    f"{what}: expected &[i64], got "
                    f"{'Vec<i64>' if src[1] == 'vec' else 'array'}"
                    " (borrow it: &v / v.as_slice())")
        raise Rt2Sa3Error(
            "SliceTypeMismatch", t[2],
            f"{what}: expected &[i64] value (&v / &a / &[..] / "
            "&vec![..] / &v[lo..hi] / v.as_slice() / slice var)")

    def _subslice_slots(self, pre, name_tok, line):
        """&src[lo..hi] / [lo..] / [..hi] / [..] / [..=hi]:
        bounds once, range trap, shifted snapshot copy."""
        base, kind, n = self._slice_src(name_tok[1])
        self._check_agg_capture(name_tok[1], line, "slice source")
        if kind == "array" and n > VEC_CAP:
            raise Rt2Sa3Error(
                "SliceCapExceeded", line,
                f"array of {n} past slice cap {VEC_CAP}")
        srclen = f"{base}_0" if kind in ("vec", "slice") else str(n)
        self.expect("[")
        lo_pre, hi_pre = [], []
        if self.peek()[0] in ("..", "..="):
            lo_e = "0"
        else:
            lo_e = self.expr(lo_pre, stop_range=True)
            self.check_scalar_text(lo_e, line)
        if self.peek()[0] not in ("..", "..="):
            raise Rt2Sa3Error(
                "SliceTypeMismatch", self.peek()[2],
                "&src[idx] is not a slice; use &src[lo..hi]")
        inclusive = self.next()[0] == "..="
        if self.peek()[0] == "]":
            if inclusive:
                raise Rt2Sa3Error(
                    "SliceTypeMismatch", self.peek()[2],
                    "&src[lo..=] needs an inclusive end")
            hi_e = None
        else:
            hi_e = self.expr(hi_pre)
            self.check_scalar_text(hi_e, line)
        self.expect("]")
        pre += lo_pre
        lov = self.fresh()
        pre.append(f"let {lov} = ({lo_e}) + 0")
        pre += hi_pre
        hiv = self.fresh()
        if hi_e is None:
            pre.append(f"let {hiv} = {srclen} + 0")
        elif inclusive:
            pre.append(f"let {hiv} = ({hi_e}) + 1")
        else:
            pre.append(f"let {hiv} = ({hi_e}) + 0")
        self.trap_if(
            pre, f"({lov} < 0) | ({hiv} < {lov}) | "
                 f"({hiv} > {srclen})")
        nv = self.fresh()
        pre.append(f"let {nv} = {hiv} - {lov}")
        slots = [nv]
        for _i in range(VEC_CAP):
            s = self.fresh()
            pre.append(f"let mut {s} = 0")
            slots.append(s)
        # shifted copy loop: select src[lov+idx], store slot idx
        idx, cur = self.fresh(), self.fresh()
        cap = n if kind == "array" else VEC_CAP
        pre.append(f"let mut {idx} = 0")
        pre.append(f"while {idx} < {nv} {{")
        pre.append(f" let mut {cur} = 0")
        for j in range(cap):
            elem = f"{base}_{j}" if kind == "array" \
                else f"{base}_{j + 1}"
            pre.append(f" if {lov} + {idx} == {j} {{")
            pre.append(f"  {cur} = {elem} + 0")
            pre.append(" }")
        for i in range(VEC_CAP):
            pre.append(f" if {idx} == {i} {{")
            pre.append(f"  {slots[i + 1]} = {cur} + 0")
            pre.append(" }")
        pre.append(f" {idx} = {idx} + 1")
        pre.append("}")
        return slots

    ITER_METHODS = ("map", "filter", "sum", "count", "collect",
                    "fold", "for_each", "next", "enumerate", "zip",
                    "rev", "skip", "take", "chain", "cloned",
                    "copied", "any", "all", "find", "position",
                    "min", "max", "product", "last", "scan",
                    "flat_map", "filter_map", "step_by", "peekable")

    def iter_chain(self, pre, core, f):
        """recv.iter()/into_iter() [.map(cl)|.filter(cl)]*
        .sum()/.count() on a Vec/slice/array base. Snapshot:
        len+elems copied into pre before the loop, closure
        captures copied at chain start, element passed by
        value. Cursor is just before the '(' of iter/into_iter
        (atom consumed `.iter`)."""
        self.expect("("); self.expect(")")
        if core in self.vecs:
            snap = self.fresh().replace("__rt_t", "__rt_u")
            for i in range(VEC_SLOTS):
                pre.append(f"let {snap}_{i} = {core}_{i} + 0")
            len_text = f"{snap}_0"
            elems = [f"{snap}_{i + 1}" for i in range(VEC_CAP)]
        else:
            n = self.arrays[core]
            snap = self.fresh().replace("__rt_t", "__rt_u")
            for i in range(n):
                pre.append(f"let {snap}_{i} = {core}_{i} + 0")
            len_text = str(n)
            elems = [f"{snap}_{i}" for i in range(n)]
        stages = []
        while self.peek()[0] == "." and \
                self.peek(1)[0] == "ID" and \
                self.peek(1)[1] in ("map", "filter"):
            self.next()
            m = self.next()
            self.expect("(")
            # |&x| / |&&x| sugar: element is a by-value copy
            if self.peek()[0] == "|" and \
                    self.peek(1)[0] in ("&", "&&") and \
                    self.peek(2)[0] == "ID":
                del self.toks[self.i + 1]
            info = self.closure_arg(m[2], f"iter.{m[1]}", pre)
            if len(info["sig"]) != 1 or \
                    info["sig"][0][0] != "scalar" or \
                    info.get("ret") is not None:
                raise Rt2Sa3Error(
                    "IteratorClosureUnsupported", m[2],
                    f"{m[1]} closure must take one scalar and "
                    "return a scalar")
            self.expect(")")
            stages.append((m[1], info, m[2]))
        if self.peek()[0] != "." or \
                self.peek(1)[0] != "ID" or \
                self.peek(1)[1] not in ("sum", "count"):
            bad = self.peek(1)[1] if self.peek()[0] == "." and \
                self.peek(1)[0] == "ID" else self.peek()[1]
            raise Rt2Sa3Error(
                "IteratorUnsupported", f[2],
                f"iterator chain needs a .sum()/.count() "
                f"terminal, got {bad!r}")
        self.next()
        term = self.next()
        if self.peek()[0] == "::":
            raise Rt2Sa3Error(
                "IteratorUnsupported", term[2],
                f"{term[1]}::<..> turbofish not modelled")
        self.expect("("); self.expect(")")
        res, idx, cur, keep = (self.fresh(), self.fresh(),
                               self.fresh(), self.fresh())
        pre.append(f"let mut {res} = 0")
        pre.append(f"let mut {idx} = 0")
        pre.append(f"while {idx} < {len_text} {{")
        pre.append(f" let mut {cur} = 0")
        for i, elem in enumerate(elems):
            pre.append(f" if {idx} == {i} {{")
            pre.append(f"  {cur} = {elem} + 0")
            pre.append(" }")
        pre.append(f" let mut {keep} = 1")
        for meth, info, mline in stages:
            stage = []
            caps = self.hoist_args(
                stage, self.closure_capture_args(info, mline))
            tmp = self.fresh()
            stage.append(
                f"let {tmp} = call @{info['mangled']}"
                f"({', '.join(caps + [cur])})")
            if meth == "map":
                stage.append(f"{cur} = {tmp} + 0")
            else:
                stage.append(f"{keep} = ({tmp} != 0)")
            pre.append(f" if {keep} != 0 {{")
            pre += ["  " + l for l in stage]
            pre.append(" }")
        pre.append(f" if {keep} != 0 {{")
        pre.append(f"  {res} = {res} + {cur}" if term[1] == "sum"
                   else f"  {res} = {res} + 1")
        pre.append(" }")
        pre.append(f" {idx} = {idx} + 1")
        pre.append("}")
        return f"({res} + 0)"

    def check_scalar_text(self, e, line):
        if self.float_of(e) is not None:
            raise Rt2Sa3Error(
                "FloatValueUnsupported", line,
                "float where an integer index/key/element is "
                "required (containers of float not modelled)")
        if self.ty_of(e) is not None:
            raise Rt2Sa3Error("StructValueInExprUnsupported",
                              line, e)
        if self.payload_of_text(e)[0]:
            raise Rt2Sa3Error("PayloadValueUnsupported", line, e)
        ckind = self.cont_of_text(e)
        if ckind is not None:
            raise Rt2Sa3Error(
                CONT_PREFIX[ckind] + "ValueUnsupported", line, e)
        if self.vec_of_text(e):
            raise Rt2Sa3Error(
                "SliceValueUnsupported"
                if self.vec_of_text(e) in self.slices
                else "VecValueUnsupported", line, e)
        if self.is_string_text(e):
            raise Rt2Sa3Error("StringTypeMismatch", line, e)

    # ---------- batch4: closures
    def capture_value(self, emitted, label, line, scope_idx=None,
                      nslots=1, ckind=None):
        """Name usable for an outer value inside the innermost
        closure being parsed; registers by-copy capture params,
        chaining through every enclosing closure whose scope cut
        is inside the binding's scope (nested closure capturing
        a grandparent variable makes the parent capture it too).
        scope_idx None = binding is outside all closures.
        Capture entries are (label, emitted, param, nslots,
        ckind): scalar nslots=1; a Vec/slice capture (batch8,
        demo 71) is the flat 17 slots under a base name, read
        -only snapshot inside the closure."""
        if not self.closure_stack:
            return emitted
        cur = emitted
        for ctx in self.closure_stack:
            if scope_idx is not None and \
                    ctx["scope_depth"] <= scope_idx:
                continue
            if cur in ctx["capture_map"]:
                cur = ctx["capture_map"][cur]
                continue
            param = f"__rt_cap_{label}"
            k = 1
            while param in self.all_ids or \
                    param in ctx["capture_map"].values():
                k += 1; param = f"__rt_cap_{label}_{k}"
            ctx["capture_map"][cur] = param
            ctx["captures"].append(
                (label, cur, param, nslots, ckind))
            cur = param
        return cur

    def resolve_closure(self, name):
        emitted = self.lookup_local(name)
        if emitted is not None and emitted in self.closure_defs:
            return self.closure_defs[emitted]
        return None

    def closure_capture_args(self, info, line):
        """Capture argument texts for calling closure info from
        the current parse context."""
        args = []
        for cap in info["captures"]:
            label, emitted = cap[0], cap[1]
            nslots = cap[3] if len(cap) > 3 else 1
            ckind = cap[4] if len(cap) > 4 else None
            if len(self.closure_stack) > info["depth"]:
                base = self.capture_value(
                    emitted, label, line, nslots=nslots,
                    ckind=ckind)
            else:
                base = emitted
            if nslots == 1:
                args.append(base)
            else:
                args += [f"{base}_{i}" for i in range(nslots)]
        return args

    def hoist_args(self, pre, texts):
        out = []
        for a in texts:
            if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|-?\d+", a) \
                    and a not in self.variant_of:
                out.append(a)
            else:
                at = self.fresh()
                pre.append(f"let {at} = {a}")
                out.append(at)
        return out

    def struct_arg_elems(self, pre, sname, line, what):
        """Field value texts for a struct argument / copy source."""
        ahead = self.agg_call_ahead()
        if ahead is not None and \
                self.toks[ahead[1]][0] in (",", ")", ";", "}", "{"):
            _kind, slots = self.agg_value_elems(
                pre, ("struct", sname), line, what)
            return slots
        if self.at_struct_literal():
            name, _lit, given = self.parse_struct_literal(pre)
            if name != sname:
                raise Rt2Sa3Error("StructTypeMismatch", line,
                                  f"{what}: {name} vs {sname}")
            return [given[f] for f, _ in self.structs[sname]]
        t = self.peek()
        _rn = self.peek(1) if t[0] == "*" and \
            self.peek(1)[0] == "ID" else t
        if _rn[0] == "ID":
            _m, _info = self.lookup_ref(_rn[1])
            if _info is not None and _info["kind"] in (
                    "refstruct", "refmutstruct") and \
                    self.toks[self.i + (2 if t[0] == "*" else 1)][0] \
                    in (",", ")", ";", "}"):
                if _info["sname"] != sname:
                    raise Rt2Sa3Error(
                        "StructTypeMismatch", _rn[2],
                        f"{what}: {_info['sname']} vs {sname}")
                if t[0] == "*":
                    self.next()
                self.next()
                self.ref_usable(_rn[1], _m, _info, _rn[2])
                return self.struct_fields_read(
                    pre, _info["target"], sname)
        if t[0] == "ID" and self.peek(1)[0] in (",", ")", ";", "}"):
            _em = self.lookup_local(t[1])
            if _em is not None and _em in self.dyn_bases:
                raise Rt2Sa3Error(
                    "DynValueUnsupported", t[2],
                    f"{what}: &dyn {self.dyn_bases[_em]} "
                    "does not escape as a struct value")
            found, vty = self.lookup_var(t[1])
            if found and vty is not None:
                if vty != sname:
                    raise Rt2Sa3Error("StructTypeMismatch", t[2],
                                      f"{what}: {vty} vs {sname}")
                if self.closure_stack and \
                        self.scope_index(t[1]) < \
                        self.closure_stack[-1]["scope_depth"]:
                    raise Rt2Sa3Error(
                        "ClosureCaptureUnsupported", t[2],
                        f"{t[1]}: struct capture not modelled")
                self.next()
                emitted = self.lookup_local(t[1]) or t[1]
                elems = []
                for f, _ in self.structs[sname]:
                    tmp = self.fresh()
                    pre.append(f"let {tmp} = {emitted}.{f}")
                    elems.append(tmp)
                return elems
        e = self.expr(pre)
        ety = self.ty_of(e)
        if ety is None:
            raise Rt2Sa3Error("StructArgUnsupported", line,
                              f"{what}: expected {sname}")
        if ety != sname:
            raise Rt2Sa3Error("StructTypeMismatch", line,
                              f"{what}: {ety} vs {sname}")
        core = e.strip().strip("()")
        if core in self.temp_given:
            return [self.temp_given[core][f]
                    for f, _ in self.structs[sname]]
        elems = []
        for f, _ in self.structs[sname]:
            tmp = self.fresh()
            pre.append(f"let {tmp} = {core}.{f}")
            elems.append(tmp)
        return elems

    def dyn_arg(self, pre, kind, line, fname, frame):
        """&dyn Trait / impl Trait argument (batch8 fam-dyn):
        parse the concrete struct value and return
        (struct name, hoisted field slot texts). The callee is
        specialised per concrete struct; field slots travel as
        trailing extra params exactly like closure captures.
        Snapshot semantics: fields are copied at the call, so
        &self trait methods read the call-point values (exact
        for a shared borrow); &mut dyn Trait is loud because
        callee field writes would not write back."""
        _tag, trait, form = kind
        if form == "refmut":
            raise Rt2Sa3Error(
                "DynMutUnsupported", line,
                f"{fname}: &mut dyn {trait} (field writes "
                "would not write back)")
        if trait not in self.traits:
            raise Rt2Sa3Error("TraitUnknown", line,
                              "dyn " + trait)
        borrowed = False
        if self.peek()[0] == "(":
            self.next()
            sname, slots = self.dyn_arg(pre, kind, line, fname,
                                        frame)
            self.expect(")")
            return sname, slots
        if self.peek()[0] == "&":
            self.next()
            if self.accept("ID", "mut"):
                # &mut place coerced to &dyn: shared snapshot
                pass
            borrowed = True
            if form == "impl":
                raise Rt2Sa3Error(
                    "DynCoerceUnsupported", line,
                    f"{fname}: impl {trait} takes the value, "
                    "not a borrow")
        sname, slots = None, None
        t = self.peek()
        if self.at_struct_literal():
            sname, _lit, given = self.parse_struct_literal(pre)
            slots = [given[f] for f, _ in self.structs[sname]]
            if form == "ref" and not borrowed:
                raise Rt2Sa3Error(
                    "DynCoerceUnsupported", line,
                    f"{fname}: &dyn {trait} needs &{sname} "
                    "{{ ... }}")
        elif t[0] == "ID" and self.peek(1)[0] in \
                (",", ")", ";", "}"):
            name = t[1]
            emitted = self.lookup_local(name)
            if emitted is not None and \
                    emitted in self.dyn_bases:
                if self.dyn_bases[emitted] != trait:
                    raise Rt2Sa3Error(
                        "DynTraitMismatch", t[2],
                        f"{fname}: {name} is &dyn "
                        f"{self.dyn_bases[emitted]}, not "
                        f"{trait}")
                dform = self.dyn_forms.get(emitted, "ref")
                if form == "ref" and not borrowed and \
                        dform != "ref":
                    raise Rt2Sa3Error(
                        "DynCoerceUnsupported", t[2],
                        f"{fname}: &dyn {trait} needs &{name}")
                if form == "impl" and dform != "impl":
                    raise Rt2Sa3Error(
                        "DynCoerceUnsupported", t[2],
                        f"{fname}: impl {trait} cannot move "
                        "out of a &dyn binding")
                self.next()
                sname = self.struct_bases[emitted]
                slots = self.struct_fields_read(
                    pre, ("struct", emitted), sname)
            elif emitted is not None and \
                    emitted in self.refs and \
                    self.refs[emitted]["kind"] in (
                        "refstruct", "refmutstruct"):
                if form == "impl":
                    raise Rt2Sa3Error(
                        "DynCoerceUnsupported", t[2],
                        f"{fname}: impl {trait} cannot move "
                        "out of a borrow")
                info = self.refs[emitted]
                self.next()
                self.ref_usable(name, emitted, info, t[2])
                sname = info["sname"]
                slots = self.struct_fields_read(
                    pre, info["target"], sname)
            elif self.lookup_var(name)[1] is not None:
                if form == "ref" and not borrowed:
                    raise Rt2Sa3Error(
                        "DynCoerceUnsupported", t[2],
                        f"{fname}: &dyn {trait} needs &{name}")
                if self.closure_stack and \
                        self.scope_index(name) < \
                        self.closure_stack[-1]["scope_depth"]:
                    raise Rt2Sa3Error(
                        "ClosureCaptureUnsupported", t[2],
                        f"{name}: struct capture not modelled")
                self.next()
                sname = self.lookup_var(name)[1]
                base = emitted or name
                self._frame_borrow_check(
                    frame,
                    {"root": self.base_root.get(
                        base, ("base", base)),
                     "through": None},
                    False, line, fname)
                slots = self.struct_fields_read(
                    pre, ("struct", base), sname)
            else:
                raise Rt2Sa3Error(
                    "DynArgUnsupported", t[2],
                    f"{fname}: {name} is not a struct value "
                    f"for dyn {trait}")
        else:
            ahead = self.agg_call_ahead()
            if ahead is not None and ahead[0][0] == "struct":
                if form == "ref" and not borrowed:
                    raise Rt2Sa3Error(
                        "DynCoerceUnsupported", line,
                        f"{fname}: &dyn {trait} needs a "
                        "borrowed place")
                sname = ahead[0][1]
                slots = self.struct_arg_elems(
                    pre, sname, line, fname)
            else:
                raise Rt2Sa3Error(
                    "DynArgUnsupported", t[2],
                    f"{fname}: expected &Struct {{ .. }} / "
                    f"&var / var implementing {trait}")
        if (trait, sname) not in self.trait_impls:
            raise Rt2Sa3Error(
                "TraitNotImplemented", line,
                f"{sname} does not implement {trait}")
        return sname, self.hoist_args(pre, slots)

    def _call_arg_one(self, pre, kind, line, fname, frame):
        """One call argument against its param kind; returns
        (hoisted slots, spec|None, writeback lines) where spec
        is ("closure", info, capture slots) or ("dyntrait",
        (trait, struct), field slots) for a specialised
        callee (batch8 fam-dyn generalises closure params).
        Borrow args register in frame for overlap / pending
        &mut read checks across the whole call."""
        old_names = set(frame["mut_names"])
        pre_len = len(pre)
        closure, wb, mut_names = None, [], set()
        if kind[0] in ("closure", "boxdynfn"):
            info = self.closure_arg(line, fname, pre)
            if len(info["sig"]) != kind[1]:
                raise Rt2Sa3Error(
                    "ClosureArity", line,
                    f"{fname} closure param wants {kind[1]} "
                    f"params, got {len(info['sig'])}")
            if len(kind) > 2 and info.get("ret") != kind[2]:
                raise Rt2Sa3Error(
                    "ClosureTypeMismatch", line,
                    f"{fname} closure param return "
                    f"{self.agg_kind_name(info.get('ret'))} vs "
                    f"{self.agg_kind_name(kind[2])}")
            caps = self.hoist_args(
                pre, self.closure_capture_args(info, line))
            closure = ("closure", info, caps)
            hoisted = []
        elif kind[0] == "dyntrait":
            sname, slots = self.dyn_arg(pre, kind, line, fname,
                                        frame)
            closure = ("dyntrait", (kind[1], sname), slots)
            hoisted = []
        elif kind[0] in ("dynfn", "dynbare"):
            raise Rt2Sa3Error(
                "DynUnsupported", line,
                f"{fname}: bare dyn type is unsized; use "
                "&dyn Fn(..) / &dyn Trait / impl Trait")
        elif kind[0] == "vecdynfn":
            raise Rt2Sa3Error(
                "DynVecParamUnsupported", line,
                f"{fname}: Vec<dyn Fn(..)> parameter not "
                "modelled (local binding only)")
        elif kind[0] in REF_KINDS:
            hoisted, wb, mut_names, _place = \
                self.borrow_arg_slots(
                pre, kind, line, fname, frame)
        elif kind[0] == "struct":
            elems = self.struct_arg_elems(pre, kind[1], line,
                                          fname)
            hoisted = self.hoist_args(pre, elems)
        elif kind[0] == "payload":
            _en, slots = self.payload_value_elems(
                pre, kind[1], line, fname)
            hoisted = self.hoist_args(pre, slots)
        elif kind[0] == "string":
            base = self.parse_string_expr(pre, kind[1], line,
                                          fname)
            hoisted = self.hoist_args(
                pre, self.string_slots(base))
        elif kind[0] in NESTED_KINDS:
            _k, slots = self.agg_value_elems(
                pre, kind, line, fname)
            hoisted = self.hoist_args(pre, slots)
        elif kind[0] == "vec":
            if self.nested_elem_ahead():
                _k, slots = self.agg_value_elems(
                    pre, kind, line, fname)
            else:
                slots = self.vec_value_slots(pre, line, fname)
            hoisted = self.hoist_args(pre, slots)
        elif kind[0] in CONT_PREFIX:
            _k, slots = self.cont_value_slots(
                pre, line, fname, want=kind[0])
            hoisted = self.hoist_args(pre, slots)
        elif kind[0] == "slice":
            slots = self.slice_value_slots(pre, line, fname)
            hoisted = self.hoist_args(pre, slots)
        elif kind[0] in ("tuple", "array"):
            raise Rt2Sa3Error(
                kind[0].capitalize() + "ParamUnsupported", line,
                fname)
        elif kind[0] == "float":
            e = self.expr(pre)
            self.check_scalar(e, line, fname)
            hoisted = [self.coerce_float(pre, e, kind[1], line,
                                         fname)]
        else:
            e = self.expr(pre)
            self.check_scalar(e, line, fname)
            if self.float_of(e) is not None:
                raise Rt2Sa3Error(
                    "FloatTypeMismatch", line,
                    f"{fname}: float argument for an integer "
                    "parameter")
            if self.ty_of(e) is not None:
                raise Rt2Sa3Error("StructArgUnsupported", line,
                                  fname)
            if self.payload_of_text(e)[0]:
                raise Rt2Sa3Error("PayloadArgUnsupported", line,
                                  fname)
            ak = self.agg_kind_of_text(e)
            if ak is not None:
                raise Rt2Sa3Error(
                    CONT_PREFIX.get(ak[0],
                                    ak[0].capitalize()) +
                    "ArgUnsupported", line, fname)
            hoisted = self.hoist_args(pre, [e])
        self._frame_read_check(frame, old_names, pre[pre_len:],
                               hoisted, line, fname)
        frame["mut_names"] |= mut_names
        return hoisted, closure, wb

    @staticmethod
    def _new_call_frame():
        return {"roots": [], "mut_names": set()}

    def call_args(self, pre, sig, line, fname, frame=None):
        """Parse `(args)` against a param-kind sig, expanding
        struct/payload/borrow args to scalar slots. Returns
        (hoisted scalar arg texts, [(sig index, spec)],
        borrow writeback lines for after the call). Spec args
        (closure / dyntrait) are not in the hoisted list: the
        callee is specialised per concrete closure/struct and
        capture/field slots pass as trailing extra args."""
        self.expect("(")
        hoisted, closures, writebacks = [], [], []
        frame = frame if frame is not None else \
            self._new_call_frame()
        for idx, kind in enumerate(sig):
            if idx:
                if not self.accept(","):
                    raise Rt2Sa3Error("CallArity", line,
                                      f"{fname} wants {len(sig)}")
                if self.peek()[0] == ")":
                    raise Rt2Sa3Error("CallArity", line,
                                      f"{fname} wants {len(sig)}")
            slots, closure, wb = self._call_arg_one(
                pre, kind, line, fname, frame)
            hoisted += slots
            writebacks += wb
            if closure is not None:
                closures.append((idx, closure))
        if sig:
            self.accept(",")
        if self.peek()[0] != ")":
            raise Rt2Sa3Error("CallArity", line,
                              f"{fname} wants {len(sig)}")
        self.expect(")")
        return hoisted, closures, writebacks

    def _closure_form_ahead(self):
        """At a closure value form: [move] |..| / &|..| /
        &move |..| / &name / Box::new(..) / parenthesised."""
        toks, j = self.toks, self.i
        while True:
            t = toks[j]
            if t[0] == "&":
                j += 1
                if toks[j][1] == "mut":
                    j += 1
                continue
            if t[0] == "(":
                j += 1
                continue
            if t[0] == "ID" and t[1] == "Box" and \
                    toks[j + 1][0] == "::" and \
                    toks[j + 2][1] == "new" and \
                    toks[j + 3][0] == "(":
                j += 4
                continue
            break
        t = toks[j]
        if t[0] in ("|", "||"):
            return True
        if t[0] == "ID" and t[1] == "move" and \
                toks[j + 1][0] in ("|", "||"):
            return True
        if t[0] == "ID" and self.resolve_closure(t[1]):
            # f(..) is a call of the closure, not the value
            return toks[j + 1][0] != "("
        return False

    def closure_arg(self, line, fname, pre=None,
                    expect_ret=None, io_error_param=False):
        """Closure value in argument position: literal or a
        let-bound closure name, optionally &-borrowed / &move /
        Box::new(..) (batch8 fam-dyn coercions: &dyn Fn and
        Box<dyn Fn> arguments are the same closure value here,
        captures snapshot at definition as everywhere).
        expect_ret / io_error_param (batch8 fam-fs and_then /
        map_err) only shape a literal closure; a let-bound
        closure is checked by the caller against expect_ret,
        and its param was not marked io::Error at definition,
        so e.kind() inside it stays loud there.
        Anything else loud."""
        if self.peek()[0] == "&":
            self.next()
            self.accept("ID", "mut")
            return self.closure_arg(line, fname, pre,
                                    expect_ret, io_error_param)
        if self.at_kw("Box") and self.peek(1)[0] == "::" and \
                self.peek(2)[1] == "new" and \
                self.peek(3)[0] == "(":
            self.next(); self.next(); self.next(); self.next()
            info = self.closure_arg(line, fname, pre,
                                    expect_ret, io_error_param)
            self.expect(")")
            return info
        if self.peek()[0] == "(":
            # parenthesised closure coercion (&|..|) / (name)
            save = self.i
            self.next()
            try:
                info = self.closure_arg(line, fname, pre,
                                    expect_ret, io_error_param)
            except Rt2Sa3Error:
                self.i = save
                raise
            self.expect(")")
            return info
        if self.peek()[0] in ("|", "||") or \
                (self.at_kw("move") and self.peek(1)[0] in ("|", "||")):
            return self.parse_closure_literal(
                pre, expect_ret=expect_ret,
                io_error_param=io_error_param)
        t = self.peek()
        if t[0] == "ID":
            info = self.resolve_closure(t[1])
            if info is not None:
                self.next()
                return info
        raise Rt2Sa3Error("ClosureArgUnsupported", line,
                          f"{fname}: expected closure literal or "
                          "let-bound closure")

    def parse_closure_literal(self, snap_pre=None,
                              expect_ret=None,
                              io_error_param=False):
        """`[move] |params| [-> ty] body` -> closure info; the
        generated fn (captures as leading params) is appended to
        closure_out. Scalar captures are copied at definition:
        later mutation of the captured variable is not seen, and
        assigning a capture inside is loud (no FnMut write-back)."""
        line = self.peek()[2]
        self.accept("ID", "move")
        self.closure_count += 1
        mangled = f"__rt_cl_{self.closure_count}"
        while mangled in self.all_ids:
            self.closure_count += 1
            mangled = f"__rt_cl_{self.closure_count}"
        params_src = []
        if self.accept("||"):
            pass
        else:
            self.expect("|")
            if self.peek()[0] != "|":
                while True:
                    pmut = bool(self.accept("ID", "mut"))
                    pt = self.peek()
                    if pt[0] in ("(", "[", "&", "&&"):
                        raise Rt2Sa3Error(
                            "ClosureParamUnsupported", pt[2],
                            "only plain [mut] name params")
                    p = self.expect("ID")
                    if p[1] in ("self", "Self", "ref"):
                        raise Rt2Sa3Error("ClosureParamUnsupported",
                                          p[2], p[1])
                    kind = ("scalar", "i64")
                    if self.accept(":"):
                        kind = self.ty()
                    if kind[0] == "float":
                        raise Rt2Sa3Error(
                            "FloatClosureUnsupported", p[2],
                            "closure float parameter not modelled")
                    if kind[0] in ("dyntrait", "dynfn",
                                   "dynbare", "boxdynfn",
                                   "vecdynfn"):
                        raise Rt2Sa3Error(
                            "DynParamUnsupported", p[2],
                            "dyn/impl Trait parameter of a "
                            "closure")
                    params_src.append((p, pmut, kind))
                    if not self.accept(","): break
                    if self.peek()[0] == "|": break
            self.expect("|")
        ret, ret_kind = "i64", None
        void_ret = True
        if self.accept("->"):
            if self.peek()[0] == "(" and self.peek(1)[0] == ")":
                self.next(); self.next()
            else:
                void_ret = False
                tyv = self.ty()
                kind, ret = tyv[0], tyv[1]
                if kind == "float":
                    raise Rt2Sa3Error(
                        "FloatClosureUnsupported", line,
                        "closure float return not modelled")
                if kind == "vec":
                    raise Rt2Sa3Error("VecReturnUnsupported",
                                      line,
                                      "closure Vec return")
                if kind in NESTED_KINDS:
                    raise Rt2Sa3Error(
                        "NestedReturnUnsupported", line,
                        "closure nested-container return")
                if kind in CONT_PREFIX:
                    raise Rt2Sa3Error(
                        CONT_PREFIX[kind] + "ReturnUnsupported",
                        line,
                        f"closure {CONT_PREFIX[kind]} return")
                if kind == "slice":
                    raise Rt2Sa3Error("SliceReturnUnsupported",
                                      line,
                                      "closure &[i64] return")
                if kind in self.AGG_KINDS:
                    ret_kind, ret = (kind, ret), "i64"
                elif kind == "closure":
                    raise Rt2Sa3Error("ClosureReturnUnsupported",
                                      line)
                elif kind in ("dyntrait", "dynfn", "dynbare",
                              "boxdynfn", "vecdynfn"):
                    raise Rt2Sa3Error(
                        "DynReturnUnsupported", line,
                        "closure dyn/impl Trait return")
                elif kind in REF_KINDS:
                    raise Rt2Sa3Error(
                        "BorrowReturnUnsupported", line,
                        "closure reference return")
        if ret_kind is None and expect_ret is not None and \
                void_ret:
            # batch8 fam-fs and_then: unannotated closure body
            # read in the receiver family (Ok(..)/Err(..)/
            # Some(..)/None ctor or same-family call)
            ret_kind, void_ret = expect_ret, False
        out_name = self.out_param_name() \
            if ret_kind is not None and \
            self.agg_slot_count(ret_kind) > 1 else None
        # parse body in a fresh fn-like scope; outer scopes stay
        # below for capture detection (scope_depth marks the cut)
        ctx = {"locals": set(), "captures": [], "capture_map": {},
               "scope_depth": len(self.scopes),
               "depth": len(self.closure_stack)}
        self.scopes.append({})
        self.binding_kinds.append({})
        saved_env, saved_ctx = self.env_stack, self.ctx
        saved_arm, saved_self = self.arm_tail, self.self_info
        saved_self_ptr = self.self_ptr
        saved_scrut = self.match_scrut
        saved_impl = self.current_impl
        # `?` inside a closure answers to the closure's own
        # return kind, never the enclosing fn's: sync cur_ret/
        # cur_out from the closure ret_kind (None unless the
        # closure is annotated -> Option/Result)
        saved_ret, saved_out = self.cur_ret, self.cur_out
        self.cur_ret = ret_kind[1] if ret_kind is not None and \
            ret_kind[0] == "payload" and \
            ret_kind[1] in self.builtins else None
        self.cur_out = out_name
        self.env_stack = [{}]
        self.ctx, self.arm_tail, self.self_info = [], None, None
        self.self_ptr = None
        self.match_scrut = None
        self.current_impl = None
        self.closure_stack.append(ctx)
        self.ret_ctx_stack.append(
            {"kind": ret_kind, "out": out_name, "name": mangled})
        params, prologue, sig = [], [], []
        try:
            for _pi, (p, pmut, kind) in enumerate(params_src):
                sig.append(kind if kind[0] in
                           ("struct", "payload", "closure",
                            "string") + REF_KINDS
                           else ("scalar",))
                if kind[0] in REF_KINDS:
                    self.env_stack[-1][p[1]] = None
                    self.bind_ref_param(p[1], p[2], pmut,
                                        kind[0], kind[1],
                                        params, prologue)
                elif kind[0] == "struct":
                    emitted = self.declare_struct(
                        p[1], p[2], kind[1], pmut)
                    self.env_stack[-1][p[1]] = kind[1]
                    self.env_stack[-1][emitted] = kind[1]
                    vals = []
                    for f, _ in self.structs[kind[1]]:
                        pname = f"__rt_cp_{p[1]}_{f}"
                        params.append(f"{pname}: i64")
                        vals.append(f"{f}: {pname}")
                    kw = "let mut" if pmut else "let"
                    prologue.append(
                        f" {kw} {emitted} = {kind[1]} "
                        f"{{ {', '.join(vals)} }}")
                elif kind[0] == "payload":
                    base = self.declare_payload(p[1], p[2], kind[1],
                                                pmut)
                    n = self.payload_slots(kind[1])
                    kw = "let mut" if pmut else "let"
                    for i in range(n):
                        pname = f"__rt_cp_{p[1]}_{i}"
                        params.append(f"{pname}: i64")
                        prologue.append(
                            f" {kw} {base}_{i} = {pname} + 0")
                elif kind[0] == "string":
                    base = self.declare_string(p[1], p[2], kind[1],
                                               pmut)
                    kw = "let mut" if pmut else "let"
                    for i in range(STR_SLOTS):
                        pname = f"__rt_cp_{p[1]}_{i}"
                        params.append(f"{pname}: i64")
                        prologue.append(
                            f" {kw} {base}_{i} = {pname} + 0")
                elif kind[0] == "closure":
                    raise Rt2Sa3Error("ClosureParamUnsupported",
                                      p[2], "closure param of closure")
                elif kind[0] in NESTED_KINDS:
                    raise Rt2Sa3Error(
                        "NestedParamUnsupported", p[2], p[1])
                elif kind[0] in ("tuple", "array", "vec",
                                 "slice") or \
                        kind[0] in CONT_PREFIX:
                    raise Rt2Sa3Error(
                        CONT_PREFIX.get(kind[0],
                                        kind[0].capitalize()) +
                        "ParamUnsupported", p[2], p[1])
                else:
                    self.env_stack[-1][p[1]] = None
                    emitted = self.declare(p[1], p[2], pmut)
                    if kind[0] == "ioerror" or \
                            (io_error_param and _pi == 0):
                        self.io_errors.add(emitted)
                    params.append(f"{emitted}: {kind[1]}")
            body_block = self.peek()[0] == "{"
            if body_block:
                body = self.block(1, "fn", tail_ok=True)
            elif ret_kind is not None:
                pre = []
                if self.peek()[0] == "ID" and \
                        self.peek()[1] in (
                            "panic", "todo", "unimplemented") \
                        and self.peek(1)[0] == "!":
                    # diverging closure body (and_then(|v|
                    # panic!(..))): trap, dummy slots unreachable
                    self.expr(pre)
                    slots = ["0"] * self.agg_slot_count(ret_kind)
                else:
                    _kind, slots = self.agg_value_elems(
                        pre, ret_kind, line, "closure body")
                body = self.agg_return_lines(
                    " ", pre, slots, self.current_ret_ctx())
            else:
                if self.vec_value_terminator() in \
                        (";", ",", ")", "}"):
                    raise Rt2Sa3Error("ClosureReturnUnsupported",
                                      line, "Vec body value")
                if self.cont_value_terminator() in \
                        (";", ",", ")", "}"):
                    raise Rt2Sa3Error("ClosureReturnUnsupported",
                                      line, "container body value")
                pre = []
                e = self.expr(pre)
                ak = self.agg_kind_of_text(e)
                if ak is not None:
                    raise Rt2Sa3Error(
                        self.agg_return_reject_name(ak),
                        line, e)
                body = self.ret_lines(" ", pre, e)
        finally:
            self.ret_ctx_stack.pop()
            self.closure_stack.pop()
            self.scopes.pop()
            self.binding_kinds.pop()
            self.env_stack, self.ctx = saved_env, saved_ctx
            self.arm_tail, self.self_info = saved_arm, saved_self
            self.self_ptr = saved_self_ptr
            self.match_scrut = saved_scrut
            self.current_impl = saved_impl
            self.cur_ret, self.cur_out = saved_ret, saved_out
        # snapshot captures at definition (by-copy semantics):
        # later mutation of the captured variable is not seen
        if snap_pre is not None:
            snapped = []
            for cap in ctx["captures"]:
                label, emitted, param = cap[0], cap[1], cap[2]
                nslots = cap[3] if len(cap) > 3 else 1
                ckind = cap[4] if len(cap) > 4 else None
                if nslots == 1:
                    snap = self.fresh()
                    snap_pre.append(
                        f"let {snap} = {emitted} + 0")
                    snapped.append(
                        (label, snap, param, 1, None))
                else:
                    snap = self.fresh().replace(
                        "__rt_t", "__rt_u")
                    for i in range(nslots):
                        snap_pre.append(
                            f"let {snap}_{i} = "
                            f"{emitted}_{i} + 0")
                    snapped.append(
                        (label, snap, param, nslots, ckind))
            ctx["captures"] = snapped
        if void_ret and body_block:
            trap = self.fresh()
            body = body + [f"L_RT_VOID_{trap[6:]}:",
                           " return 0"]
        cap_params = []
        for cap in ctx["captures"]:
            param = cap[2]
            nslots = cap[3] if len(cap) > 3 else 1
            if nslots == 1:
                cap_params.append(f"{param}: i64")
            else:
                cap_params += [f"{param}_{i}: i64"
                               for i in range(nslots)]
        if out_name is not None:
            params = params + [f"{out_name}: ptr"]
        self.closure_out.append(
            f"@{mangled}({', '.join(cap_params + params)}) "
            f"-> {ret}:")
        self.closure_out += prologue + body
        self.closure_out.append("")
        return {"mangled": mangled, "sig": sig, "ret": ret_kind,
                "captures": ctx["captures"], "depth": ctx["depth"]}


    def lookup_local(self, name):
        for sc in reversed(self.scopes):
            if name in sc:
                return sc[name]
        return None

    def parse_enum_at(self, i):
        """Parse `enum Name { A, B = 5, C }` at token index i.
        Returns (name, [(variant, value)], next_index). Syntax and
        payload/discriminant rejects only; cross-decl collision
        checks live in prescan_enums (needs every decl first)."""
        toks = self.toks
        line = toks[i][2]
        i += 1  # enum
        if toks[i][0] != "ID":
            raise Rt2Sa3Error("EnumMalformed", toks[i][2],
                              f"expected enum name got {toks[i][1]!r}")
        name, name_line = toks[i][1], toks[i][2]; i += 1
        if name in KEYWORDS or name.startswith(("__sa2_", "L_SA2_")):
            raise Rt2Sa3Error("EnumNameReserved", name_line, name)
        if toks[i][0] == "<":
            raise Rt2Sa3Error("GenericUnsupported", toks[i][2], name)
        if toks[i][0] == ":":
            raise Rt2Sa3Error("EnumReprUnsupported", toks[i][2], name)
        if toks[i][0] == "ID" and toks[i][1] == "where":
            raise Rt2Sa3Error("WhereUnsupported", toks[i][2], name)
        if toks[i][0] != "{":
            raise Rt2Sa3Error("EnumMalformed", toks[i][2],
                              f"expected {{ got {toks[i][1]!r}")
        i += 1
        variants, seen, nxt = [], set(), 0
        while True:
            t = toks[i]
            if t[0] == "}":
                i += 1; break
            if t[0] == "EOF":
                raise Rt2Sa3Error("EnumMalformed", t[2], "unterminated enum")
            if t[0] != "ID":
                raise Rt2Sa3Error("EnumMalformed", t[2],
                                  f"expected variant got {t[1]!r}")
            var, var_line = t[1], t[2]; i += 1
            if var in KEYWORDS or var.startswith(("__sa2_", "L_SA2_")):
                raise Rt2Sa3Error("EnumVariantReserved", var_line, var)
            if var in seen:
                raise Rt2Sa3Error("EnumDuplicateVariant", var_line, var)
            seen.add(var)
            arity, fields = 0, None
            if toks[i][0] == "(":
                i += 1
                while toks[i][0] != ")":
                    tt = toks[i]
                    if tt[0] in ("&", "&&"):
                        raise Rt2Sa3Error(
                            "BorrowContainerUnsupported", tt[2],
                            "reference payload slot")
                    if tt[0] != "ID" or (tt[1] not in TYPES and
                                         tt[1] not in self.enums and
                                         tt[1] not in self.builtins):
                        # payload slot is one i64 word; struct/tuple/
                        # container payload would need nested flatten
                        raise Rt2Sa3Error(
                            "EnumPayloadTypeUnsupported", tt[2],
                            f"{name}::{var} payload {tt[1]!r}")
                    arity += 1; i += 1
                    if toks[i][0] == "<":
                        raise Rt2Sa3Error(
                            "EnumPayloadTypeUnsupported", toks[i][2],
                            f"{name}::{var} generic payload")
                    if toks[i][0] == ",":
                        i += 1; continue
                    if toks[i][0] == ")":
                        break
                    raise Rt2Sa3Error("EnumMalformed", toks[i][2],
                                      f"{name}::{var} payload")
                i += 1  # )
                if arity == 0:
                    raise Rt2Sa3Error("EnumPayloadUnsupported", var_line,
                                      f"{name}::{var}() empty payload")
            elif toks[i][0] == "{":
                i += 1
                fields = []
                while toks[i][0] != "}":
                    ft = toks[i]
                    if ft[0] != "ID":
                        raise Rt2Sa3Error("EnumMalformed", ft[2],
                                          f"{name}::{var} field")
                    fname = ft[1]; i += 1
                    if fname in fields:
                        raise Rt2Sa3Error("EnumDuplicateField", ft[2],
                                          fname)
                    if toks[i][0] != ":":
                        raise Rt2Sa3Error("EnumMalformed", toks[i][2],
                                          f"{name}::{var}.{fname}")
                    i += 1
                    tt = toks[i]
                    if tt[0] != "ID" or (tt[1] not in TYPES and
                                         tt[1] not in self.enums):
                        raise Rt2Sa3Error(
                            "EnumPayloadTypeUnsupported", tt[2],
                            f"{name}::{var}.{fname} {tt[1]!r}")
                    fields.append(fname); i += 1
                    if toks[i][0] == ",":
                        i += 1; continue
                    if toks[i][0] == "}":
                        break
                    raise Rt2Sa3Error("EnumMalformed", toks[i][2],
                                      f"{name}::{var} fields")
                i += 1  # }
                arity = len(fields)
                if arity == 0:
                    raise Rt2Sa3Error("EnumPayloadUnsupported", var_line,
                                      f"{name}::{var} empty fields")
            if toks[i][0] == "=" and arity:
                raise Rt2Sa3Error("EnumDiscriminantUnsupported",
                                  toks[i][2],
                                  f"{name}::{var} payload discriminant")
            if toks[i][0] == "=":
                i += 1
                sign = -1 if toks[i][0] == "-" else 1
                if sign < 0:
                    i += 1
                if toks[i][0] != "INT":
                    raise Rt2Sa3Error("EnumDiscriminantUnsupported",
                                      toks[i][2], f"{name}::{var}")
                nxt = sign * int(toks[i][1]); i += 1
                if toks[i][0] in ("+", "-", "*", "/", "%", "<<", ">>",
                                  "&", "^", "|", "(", "."):
                    raise Rt2Sa3Error("EnumDiscriminantUnsupported",
                                      toks[i][2], f"{name}::{var}")
            if not I64_MIN <= nxt <= I64_MAX:
                raise Rt2Sa3Error("EnumDiscriminantOutOfRange",
                                  var_line, f"{name}::{var} = {nxt}")
            variants.append((var, nxt, arity, fields))
            nxt += 1
            if toks[i][0] == ",":
                i += 1; continue
            if toks[i][0] == "}":
                continue
            raise Rt2Sa3Error("EnumMalformed", toks[i][2],
                              f"expected , or }} got {toks[i][1]!r}")
        if not variants:
            raise Rt2Sa3Error("EnumEmpty", line, name)
        return name, variants, i

    def prescan_enums(self):
        """Collect top-level enum decls before parsing items, so a
        fn may use an enum declared later in the source. Nested
        enum (brace depth > 0) is a loud reject: hoisting it would
        leak its scope."""
        decls, i, depth = [], 0, 0
        toks = self.toks
        while toks[i][0] != "EOF":
            t = toks[i]
            if t[0] == "ID" and t[1] == "enum":
                if depth > 0:
                    raise Rt2Sa3Error("EnumNestedUnsupported", t[2])
                name, variants, i = self.parse_enum_at(i)
                decls.append((name, variants, t[2]))
                continue
            if t[0] == "{":
                depth += 1
            elif t[0] == "}":
                depth -= 1
            i += 1
        enum_names = {name for name, _, _ in decls}
        for name, variants, line in decls:
            if name in self.enums:
                raise Rt2Sa3Error("EnumRedefinition", line, name)
            self.enums[name] = {v: val for v, val, _, _ in variants}
            self.enum_payloads[name] = {
                v: (ar, fl) for v, _, ar, fl in variants}
            if any(ar for _, _, ar, _ in variants):
                self.payload_enums.add(name)
            self.enum_order.append(name)
            for var, val, _ar, _fl in variants:
                if var in enum_names:
                    raise Rt2Sa3Error("EnumVariantCollidesEnum", line, var)
                if var in ("RESULT_OK", "RESULT_ERR"):
                    # sa3 pre-seeds these consts; a variant would
                    # silently overwrite the Result tag values.
                    raise Rt2Sa3Error("EnumVariantCollidesConst", line, var)
                if var in self.variant_of:
                    # sa3 bare variants share one global const table,
                    # so even qualified-only duplicates cannot lower.
                    raise Rt2Sa3Error(
                        "EnumVariantCollidesVariant", line,
                        f"{var} in {self.variant_of[var][0]} and {name}")
                self.variant_of[var] = (name, val)

    # ---------- generic-shape detection (fam6: reject loudly, never
    # misread <...> as comparison/shift; monomorphisation is later)
    @staticmethod
    def type_like(name):
        """Primitive type, CamelCase type, or single-letter type param.
        SCREAMING constants (MAX) and lowercase vars are NOT type-like,
        so `a < MAX > (c)` / `a < b > (c)` stay comparisons."""
        if name in TYPES:
            return True
        return name[:1].isupper() and not (len(name) > 1 and name.isupper())

    def generic_call_ahead(self, start):
        """True if toks[start:] is `<args>` (or `<<..>>` nested
        spelling) forming a generic instantiation in expression
        position, which must not be parsed as comparison/shift:
        `id<i64>(1)`, `id<i64> - 1` and `id<i64> y` would otherwise
        silently compile as `(id < i64) > rhs`. Args are type-like
        names, paths, nested <...>, container/fn/dyn type forms, or
        const literals; a lowercase variable arg means it really is
        a comparison, so bail out. Const-only args (`id<3>`) count
        only when followed by `(`, `::` or `{`, so the chained
        comparison `x < 3 > y` keeps its old reading."""
        toks, i, depth = self.toks, start, 0
        if toks[i][0] == "<<":
            depth, i = 2, i + 1
        elif toks[i][0] == "<":
            depth, i = 1, i + 1
        else:
            return False
        expect_arg, saw_type = True, False
        while i < len(toks):
            kind, val = toks[i][0], toks[i][1]
            if kind == "EOF":
                return False
            if expect_arg:
                if kind == "INT" or (kind == "ID" and val in ("true", "false")):
                    i += 1; expect_arg = False; continue
                if kind == "-" and toks[i + 1][0] == "INT":
                    i += 2; expect_arg = False; continue
                if kind in ("&", "*") or (kind == "ID" and val in
                        ("const", "mut", "dyn", "impl", "fn", "unsafe")):
                    # &T / *const T / dyn Trait / fn(..) arg prefix;
                    # the following atom decides (a < &b> bails on b)
                    i += 1; continue
                if kind in ("[", "(", "{"):
                    j = self.type_span_end(i)
                    if j is None:
                        return False
                    if kind != "{":
                        saw_type = True
                    i, expect_arg = j, False; continue
                if kind != "ID":
                    return False
                # path arg std::vec::Vec<..>: lowercase segments ok
                # only when followed by :: ; final segment type-like
                while toks[i + 1][0] == "::" and toks[i + 2][0] == "ID":
                    i += 2
                if not self.type_like(toks[i][1]):
                    return False
                saw_type = True
                i += 1; expect_arg = False; continue
            if kind == "<":
                depth += 1; i += 1; expect_arg = True; continue
            if kind == "<<":
                depth += 2; i += 1; expect_arg = True; continue
            if kind in (",", "+", ":", "=", "->"):
                # arg separator, bound `T: Clone + Send`, assoc
                # `Item = i64`, fn-pointer return `fn(..) -> T`
                i += 1; expect_arg = True; continue
            if kind == ">":
                depth -= 1; i += 1
            elif kind == ">>":
                depth -= 2; i += 1
            else:
                return False
            if depth == 0:
                return saw_type or toks[i][0] in ("(", "::", "{")
            if depth < 0:
                return False
            expect_arg = False
        return False

    def type_span_end(self, start):
        """Index just past a balanced [..]/(..)/{..} type-arg span,
        or None if it reads as an expression instead: `[i64; 3]`,
        `(i64, i64)`, `{3}` are type/const args, `(b)`/`(MAX)` are
        parenthesised comparison operands and must bail out."""
        toks = self.toks
        open_kind = toks[start][0]
        close = {"[": "]", "(": ")", "{": "}"}[open_kind]
        if open_kind == "[":
            nxt = toks[start + 1]
            if not (nxt[0] in ("[", "(", "&") or
                    (nxt[0] == "ID" and self.type_like(nxt[1]))):
                return None
        i, depth = start + 1, 1
        while i < len(toks):
            kind, val = toks[i][0], toks[i][1]
            if kind == "EOF":
                return None
            if kind == open_kind:
                depth += 1
            elif kind == close:
                depth -= 1
                if depth == 0:
                    return i + 1
            elif open_kind == "(" and kind == "ID" and \
                    not self.type_like(val) and \
                    toks[i + 1][0] != "::" and val not in (
                        "fn", "dyn", "impl", "mut", "const",
                        "true", "false"):
                return None
            i += 1
        return None

    def header_has_generic(self):
        """struct/enum/impl/trait header (up to `{` or `;`) carries
        <...> or a where clause. Body contents are past the `{`, so
        `struct S { x: Vec<i64> }` stays plain StructUnsupported."""
        i = self.i + 1
        while i < len(self.toks):
            kind, val = self.toks[i][0], self.toks[i][1]
            if kind in ("{", ";", "EOF"):
                return False
            if kind == "<" or (kind == "ID" and val == "where"):
                return True
            i += 1
        return False

    def const_generic_ahead(self):
        """fn name<const N: usize> / <T, const N: usize>: a `const`
        inside the <...> right after the fn name."""
        i, depth = self.i, 0
        while i < len(self.toks):
            kind, val = self.toks[i][0], self.toks[i][1]
            if kind == "<":
                depth += 1
            elif kind == ">":
                depth -= 1
                if depth == 0:
                    return False
            elif kind == ">>":
                depth -= 2
                if depth <= 0:
                    return False
            elif kind == "ID" and val == "const" and depth >= 1:
                return True
            elif kind in ("{", ";", "EOF"):
                return False
            i += 1
        return False

    # ---------- struct type tracking (validation only; mutability
    # is the sa3 layer's job, deliberately not checked here)
    def lookup_var(self, name):
        for env in reversed(self.env_stack):
            if name in env: return True, env[name]
        return False, None

    def ty_of(self, text):
        """Struct type name of an emitted expr text, or None (scalar).
        Struct values only ever appear as a tracked var or a hoisted
        literal temp, so name lookup is exact."""
        m = re.fullmatch(r"\(+([A-Za-z_][A-Za-z0-9_]*)\)+", text.strip())
        name = m.group(1) if m else text.strip()
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", name):
            return None
        if name in self.temp_ty: return self.temp_ty[name]
        return self.lookup_var(name)[1]

    def check_field(self, recv, field, line):
        """Validate recv.field; return recv's struct type name."""
        found, ty = self.lookup_var(recv)
        if not found:
            raise Rt2Sa3Error("StructFieldReceiverUnknown", line, recv)
        if ty is None:
            raise Rt2Sa3Error("StructFieldOnScalar", line, recv)
        if field not in [f for f, _ in self.structs[ty]]:
            raise Rt2Sa3Error("StructUnknownField", line, f"{ty}.{field}")
        return ty

    def parse_struct_literal(self, pre):
        """Parse `Name { f: expr, g, ... }` at the cursor; return
        (name, sa3 literal text in declaration field order). Field
        value pre-statements are appended to pre. sa3 zero-fills
        missing fields silently, so completeness is checked here."""
        name_tok = self.expect("ID")
        name = name_tok[1]
        self.expect("{")
        saved, self.no_struct_lit = self.no_struct_lit, False
        given = {}
        while self.peek()[0] != "}":
            if self.peek()[0] in (".", ".."):
                raise Rt2Sa3Error("StructUpdateUnsupported",
                                  self.peek()[2], name)
            f = self.expect("ID")
            if f[1] in given:
                raise Rt2Sa3Error("StructLiteralDuplicateField", f[2], f[1])
            if f[1] not in [x for x, _ in self.structs[name]]:
                raise Rt2Sa3Error("StructUnknownField", f[2],
                                  f"{name}.{f[1]}")
            if self.accept(":"):
                self.check_container_borrow(f[2], name)
                v = self.expr(pre)
            else:
                self.check_for_scope(f[1], f[2])
                v = self.lookup_local(f[1]) or f[1]  # shorthand {x}
                if v in self.refs:
                    raise Rt2Sa3Error(
                        "BorrowContainerUnsupported", f[2],
                        f"{name}.{f[1]}: reference stored in "
                        "a struct")
            # sa3 struct literal stores field values verbatim: an
            # enum variant there would reach SA unresolved.
            q = re.fullmatch(r"([A-Za-z_][A-Za-z0-9_]*)\."
                             r"([A-Za-z_][A-Za-z0-9_]*)", v.strip())
            if q and q.group(1) in self.enums:
                v = str(self.enums[q.group(1)][q.group(2)])
            elif v.strip() in self.variant_of and \
                    self.lookup_local(v.strip()) is None:
                v = str(self.variant_of[v.strip()][1])
            if self.float_of(v) is not None:
                raise Rt2Sa3Error(
                    "FloatFieldUnsupported", f[2],
                    f"{name}.{f[1]}: float struct field not "
                    "modelled (sa3 struct field types are "
                    "i64-class)")
            if self.ty_of(v) is not None or \
                    self.agg_kind_of_text(v) is not None:
                raise Rt2Sa3Error("StructFieldTypeMismatch", f[2],
                                  f"{name}.{f[1]} is i64-class")
            given[f[1]] = v
            if not self.accept(","): break
        self.expect("}")
        self.no_struct_lit = saved
        missing = [f for f, _ in self.structs[name] if f not in given]
        if missing:
            raise Rt2Sa3Error("StructMissingField", name_tok[2],
                              f"{name} missing {', '.join(missing)}")
        inner = ", ".join(f"{f}: {given[f]}" for f, _ in self.structs[name])
        return name, f"{name} {{ {inner} }}", given

    def at_struct_literal(self):
        t = self.peek()
        return t[0] == "ID" and t[1] in self.structs and \
            self.peek(1)[0] == "{"
    def fresh_flag(self):
        while True:
            self.tmp += 1
            name = f"__rt_b{self.tmp}"
            if name not in self.all_ids:
                return name


    def lookup_kind(self, name):
        for sc in reversed(self.binding_kinds):
            if name in sc:
                return sc[name]
        return "plain"

    def check_for_scope(self, name, line):
        if name in self.expired_for and \
                all(name not in sc for sc in self.scopes):
            raise Rt2Sa3Error("ForVarOutOfScope", line,
                              f"{name} is only in scope inside its for body")

    # ---------- batch6 fam-borrow helpers
    # A ref binding maps (scopes) to a marker; refs[marker] is
    # {kind, sname, mut_borrow, bind_mut, root, target, moved,
    # name}. Targets: scalar ("var", emitted) / ("field", base,
    # field) / ("selffield", field) / ("value", text) /
    # ("ptr", ptr) / ("fieldlocal", local, ptr|None, offset);
    # struct ("struct", base) / ("self",) / ("fields", {f: local})
    # / ("ptrfields", ptr, {f: local}). Root keys identify the
    # borrowed place's binding for alias registration.
    @staticmethod
    def _root_eq(a, b):
        if a is None or b is None or a[0] != b[0] or \
                len(a) != len(b):
            return False
        for x, y in zip(a[1:], b[1:]):
            if isinstance(x, dict) or isinstance(y, dict):
                if x is not y:
                    return False
            elif x != y:
                return False
        return True

    def lookup_binding(self, name):
        for sc in reversed(self.scopes):
            if name in sc:
                return sc, sc[name]
        return None, None

    def binding_mut_of(self, name):
        scope, _emitted = self.lookup_binding(name)
        if scope is None:
            return False if name in self.consts else None
        entry = self.binding_mut.get(id(scope))
        if entry is not None and entry[0] is scope and \
                name in entry[1]:
            return entry[1][name]
        kind = self.lookup_kind(name)
        if kind == "for_mut":
            return True
        if kind == "for_immut":
            return False
        return False if name in self.consts else None

    def root_of(self, name):
        scope, _emitted = self.lookup_binding(name)
        return ("bind", scope, name) if scope is not None \
            else ("name", name)

    def lookup_ref(self, name):
        marker = self.lookup_local(name)
        if marker is not None and marker in self.refs:
            return marker, self.refs[marker]
        return None, None

    def ref_usable(self, name, marker, info, line):
        if info["moved"]:
            raise Rt2Sa3Error(
                "BorrowMovedUnsupported", line,
                f"{name}: &mut reference was moved")
        if self.closure_stack and \
                self.scope_index(name) < \
                self.closure_stack[-1]["scope_depth"]:
            raise Rt2Sa3Error(
                "ClosureCaptureUnsupported", line,
                f"{name}: reference capture not modelled")

    def _borrow_live(self, entry):
        return any(entry["scope"] is sc for sc in self.scopes)

    def borrow_conflict(self, root, mut, line, exempt=None,
                        what="borrow"):
        """Lexical alias rule: while a borrow of root is live,
        a new borrow conflicts iff either side is &mut."""
        if root is None:
            return
        for entry in self.live_borrows:
            if entry["marker"] == exempt:
                continue
            if self._root_eq(entry["root"], root) and \
                    self._borrow_live(entry) and \
                    (mut or entry["mut"]):
                raise Rt2Sa3Error(
                    "BorrowAliasUnsupported", line,
                    f"{what}: root already borrowed "
                    f"({'&mut' if entry['mut'] else '&'}) in "
                    "this scope; end that borrow's block first")

    def register_borrow(self, root, mut, marker):
        if root is not None and self.scopes:
            self.live_borrows.append(
                {"root": root, "mut": mut,
                 "scope": self.scopes[-1], "marker": marker})

    def check_no_live_borrow(self, root, line, what):
        if root is None:
            return
        for entry in self.live_borrows:
            if self._root_eq(entry["root"], root) and \
                    self._borrow_live(entry):
                raise Rt2Sa3Error(
                    "BorrowAliasUnsupported", line,
                    f"{what}: place is borrowed in this scope; "
                    "write through the reference or end its "
                    "block first")

    def new_ref_marker(self):
        while True:
            self.ref_count += 1
            marker = f"__rt_ref{self.ref_count}"
            if marker not in self.all_ids:
                return marker

    def bind_ref(self, name, line, marker, info):
        if name in KEYWORDS:
            raise Rt2Sa3Error("BindingNameReserved", line, name)
        if self.scopes:
            self.scopes[-1][name] = marker
        if self.binding_kinds:
            self.binding_kinds[-1][name] = "plain"
        if self.env_stack:
            self.env_stack[-1][name] = None
        if self.closure_stack:
            self.closure_stack[-1]["locals"].add(marker)
        self.refs[marker] = info
        self._record_mut(name, info["bind_mut"])
        return marker

    def scalar_read(self, pre, target):
        kind = target[0]
        if kind == "var":
            return f"({target[1]} + 0)"
        if kind == "value":
            return f"({target[1]} + 0)"
        if kind == "field":
            tmp = self.fresh()
            pre.append(f"let {tmp} = {target[1]}.{target[2]}")
            return tmp
        if kind == "selffield":
            return f"({self.self_info[2][target[1]]} + 0)"
        if kind == "fieldlocal":
            return f"({target[1]} + 0)"
        if kind == "ptr":
            tmp = self.fresh()
            pre.append(f"let {tmp} = load {target[1]}+0 as i64")
            return tmp
        raise AssertionError(target)

    def scalar_write_lines(self, pre, target, e, op, line):
        """Unpadded statement lines for `*place op= e`; hoists
        go to pre (executed before the returned lines)."""
        kind = target[0]
        if kind == "value":
            raise Rt2Sa3Error("BorrowMutateUnsupported", line,
                              "write through a shared reference")
        if kind == "var":
            name = target[1]
            if op in COMPOUND_EXPAND:
                return [f"{name} = {name} "
                        f"{COMPOUND_EXPAND[op]} ({e})"]
            return [f"{name} {op} {e}"]
        if kind == "field":
            base, field = target[1], target[2]
            if op == "=":
                v = e
                if not re.fullmatch(
                        r"[A-Za-z_][A-Za-z0-9_]*|-?\d+", v):
                    v = self.fresh()
                    pre.append(f"let {v} = {e}")
                return [f"{base}.{field} = {v}"]
            tmp = self.fresh()
            lines = [f"let mut {tmp} = {base}.{field}"]
            if op in COMPOUND_EXPAND:
                lines.append(f"{tmp} = {tmp} "
                             f"{COMPOUND_EXPAND[op]} ({e})")
            else:
                lines.append(f"{tmp} {op} {e}")
            lines.append(f"{base}.{field} = {tmp}")
            return lines
        if kind in ("selffield", "fieldlocal"):
            if kind == "selffield":
                local = self.self_info[2][target[1]]
                ptr = self.self_ptr if self.self_info[1] == \
                    "refmut" else None
                off = [f for f, _ in
                       self.structs[self.self_info[0]]].index(
                           target[1]) * 8
            else:
                local, ptr, off = target[1], target[2], target[3]
            if op in COMPOUND_EXPAND:
                lines = [f"{local} = {local} "
                         f"{COMPOUND_EXPAND[op]} ({e})"]
            else:
                lines = [f"{local} {op} {e}"]
            if ptr is not None:
                lines.append(f"store {ptr}+{off}, {local} as i64")
            return lines
        if kind == "ptr":
            ptr = target[1]
            if op == "=":
                v = e
                if not re.fullmatch(
                        r"[A-Za-z_][A-Za-z0-9_]*|-?\d+", v) or \
                        v in self.variant_of:
                    v = self.fresh()
                    pre.append(f"let {v} = {e}")
                return [f"store {ptr}+0, {v} as i64"]
            tmp = self.fresh()
            lines = [f"let mut {tmp} = load {ptr}+0 as i64"]
            if op in COMPOUND_EXPAND:
                lines.append(f"{tmp} = {tmp} "
                             f"{COMPOUND_EXPAND[op]} ({e})")
            else:
                lines.append(f"{tmp} {op} {e}")
            lines.append(f"store {ptr}+0, {tmp} as i64")
            return lines
        raise AssertionError(target)

    def struct_field_read(self, pre, target, sname, field):
        kind = target[0]
        if kind == "struct":
            tmp = self.fresh()
            pre.append(f"let {tmp} = {target[1]}.{field}")
            return tmp
        if kind == "self":
            return f"({self.self_info[2][field]} + 0)"
        if kind in ("fields", "ptrfields"):
            locals_ = target[1] if kind == "fields" else target[2]
            return f"({locals_[field]} + 0)"
        raise AssertionError(target)

    def struct_fields_read(self, pre, target, sname):
        return [self.struct_field_read(pre, target, sname, f)
                for f, _ in self.structs[sname]]

    def struct_field_write_lines(self, pre, target, sname,
                                 field, e, op, line):
        kind = target[0]
        if kind == "struct":
            return self.scalar_write_lines(
                pre, ("field", target[1], field), e, op, line)
        if kind == "self":
            return self.scalar_write_lines(
                pre, ("selffield", field), e, op, line)
        if kind == "ptrfields":
            ptr, locals_ = target[1], target[2]
            off = [f for f, _ in
                   self.structs[sname]].index(field) * 8
            return self.scalar_write_lines(
                pre, ("fieldlocal", locals_[field], ptr, off),
                e, op, line)
        raise Rt2Sa3Error("BorrowMutateUnsupported", line,
                          "write through a shared reference")

    def place_read_names(self, place):
        """Emitted identifiers a later arg must not read while a
        &mut borrow of this place is pending in the same call."""
        target, names = place["target"], set()
        kind = target[0]
        if kind == "var":
            names.add(target[1])
        elif kind in ("field", "struct"):
            names.add(target[1])
        elif kind == "selffield":
            names.add(self.self_info[2][target[1]])
            if self.self_ptr:
                names.add(self.self_ptr)
        elif kind == "self":
            names.update(self.self_info[2].values())
            if self.self_ptr:
                names.add(self.self_ptr)
        elif kind == "ptr":
            names.add(target[1])
        elif kind == "fieldlocal":
            names.add(target[1])
            if target[2]:
                names.add(target[2])
        elif kind == "fields":
            names.update(target[1].values())
        elif kind == "ptrfields":
            names.add(target[1])
            names.update(target[2].values())
        return names

    def _place_from_info(self, marker, info, syntax_mut):
        form = "struct" if info["kind"] in (
            "refstruct", "refmutstruct") else "scalar"
        return {"form": form, "sname": info.get("sname"),
                "root": info["root"], "target": info["target"],
                "mut_ok": info["mut_borrow"],
                "through": marker, "syntax_mut": syntax_mut,
                "forward": True, "temp": False}

    def _check_capture_place(self, name, line):
        if self.closure_stack and \
                self.scope_index(name) < \
                self.closure_stack[-1]["scope_depth"]:
            raise Rt2Sa3Error(
                "ClosureCaptureUnsupported", line,
                f"{name}: borrow of a captured variable not "
                "modelled")

    def parse_borrow_operand(self, pre, line, context):
        """Parse a borrow operand at the cursor: `&place`,
        `&mut place`, `&*r` / `&mut *r` reborrow, or a bare ref
        binding name (forward/copy/move). Returns a place dict;
        the caller checks the terminator and the wanted kind.
        Temporary shared borrows (&42, &(x+1), &f(), &P{..})
        materialise as value/struct-temp places."""
        t = self.peek()
        if t[0] == "ID":
            marker, info = self.lookup_ref(t[1])
            if marker is not None and self.peek(1)[0] in (
                    ",", ")", ";", "}"):
                self.next()
                self.ref_usable(t[1], marker, info, t[2])
                return self._place_from_info(
                    marker, info, info["mut_borrow"])
        if t[0] == "&&":
            raise Rt2Sa3Error("BorrowNestedUnsupported", t[2],
                              "&&T double reference")
        if t[0] != "&":
            raise Rt2Sa3Error(
                "BorrowTypeMismatch", t[2],
                f"{context}: expected a borrow (&place), got "
                f"{t[1]!r}")
        self.next()
        mut = bool(self.accept("ID", "mut"))
        nt = self.peek()
        if nt[0] in ("&", "&&"):
            raise Rt2Sa3Error("BorrowNestedUnsupported", nt[2],
                              "& &T double reference")
        if nt[0] == "ID" and nt[1] == "mut":
            raise Rt2Sa3Error("BorrowTypeMismatch", nt[2],
                              "&mut mut")
        if nt[0] == "ID" and nt[1] in ("str", "String"):
            raise Rt2Sa3Error(
                "BorrowUnsupported" if mut else
                "BorrowTypeMismatch", nt[2],
                "&mut String" if mut else
                "&str is a flat string copy, not a borrow")
        # &*r / &mut *r reborrow (also &(*r))
        star = None
        if nt[0] == "*":
            star = nt
        elif nt[0] == "(" and self.peek(1)[0] == "*" and \
                self.peek(2)[0] == "ID" and \
                self.peek(3)[0] == ")":
            self.next()
            star = self.peek()
        if star is not None:
            self.next()  # *
            name_tok = self.expect("ID")
            if star is not None and self.peek()[0] == ")" and \
                    nt[0] == "(":
                self.next()
            marker, info = self.lookup_ref(name_tok[1])
            if marker is None:
                raise Rt2Sa3Error(
                    "DerefUnsupported", star[2],
                    f"*{name_tok[1]} is not a reference")
            self.ref_usable(name_tok[1], marker, info,
                            name_tok[2])
            if mut and not info["mut_borrow"]:
                raise Rt2Sa3Error(
                    "BorrowMutateUnsupported", star[2],
                    f"&mut *{name_tok[1]} through a shared "
                    "reference")
            return self._place_from_info(marker, info, mut)
        # &(place) parenthesised place
        if nt[0] == "(":
            inner = [self.peek(k)[0] for k in range(1, 6)]
            place_form = inner[0] == "ID" and (
                inner[1] == ")" or
                (inner[1] == "." and inner[2] == "ID" and
                 inner[3] == ")"))
            if place_form:
                self.next()  # (
                place = self._borrow_place_inner(pre, line, mut)
                self.expect(")")
                return place
        if nt[0] == "ID" and (
                self.peek(1)[0] in (",", ")", ";", "}", "+", "-",
                                    "*", "/", "%", "==", "!=",
                                    "<", ">", "<=", ">=", "&&",
                                    "||", "&", "|", "^", "<<",
                                    ">>", "=", "+=", "-=", "*=") or
                (self.peek(1)[0] == "." and
                 self.peek(2)[0] == "ID" and
                 self.peek(3)[0] != "(")):
            return self._borrow_place_inner(pre, line, mut)
        if nt[0] == "ID" and (
                (self.peek(1)[0] == "." and
                 self.peek(2)[0] == "INT") or
                self.peek(1)[0] == "["):
            raise Rt2Sa3Error(
                "BorrowPlaceUnsupported", nt[2],
                f"&{nt[1]}: container element place not "
                "modelled")
        # temporary shared borrow
        if mut:
            raise Rt2Sa3Error(
                "BorrowMutTemporaryUnsupported", nt[2],
                "&mut of a temporary value")
        if nt[0] == "-" and self.peek(1)[0] == "INT":
            self.next()
            v = self.next()
            return {"form": "scalar", "sname": None, "root": None,
                    "target": ("value", f"-{v[1]}"),
                    "mut_ok": False, "through": None,
                    "syntax_mut": False, "forward": False,
                    "temp": True}
        e = self.atom(pre)
        if self.peek()[0] in ("+", "-", "*", "/", "%", "==",
                               "!=", "<", ">", "<=", ">=",
                               "&&", "||", "&", "|", "^", "<<",
                               ">>", "as"):
            raise Rt2Sa3Error(
                "BorrowEscapeUnsupported", self.peek()[2],
                "borrow used as a value operand")
        core = e.strip().strip("()")
        if core in self.temp_ty:
            return {"form": "struct",
                    "sname": self.temp_ty[core],
                    "root": ("temp", core),
                    "target": ("struct", core),
                    "mut_ok": False, "through": None,
                    "syntax_mut": False, "forward": False,
                    "temp": True}
        self.check_scalar(e, line, "borrow temporary")
        if self.ty_of(e) is not None or \
                self.agg_kind_of_text(e) is not None:
            raise Rt2Sa3Error("BorrowPlaceUnsupported", line,
                              "borrow of an aggregate temporary")
        return {"form": "scalar", "sname": None, "root": None,
                "target": ("value", e), "mut_ok": False,
                "through": None, "syntax_mut": False,
                "forward": False, "temp": True}

    def _borrow_place_inner(self, pre, line, mut):
        """Place after `&`/`&mut` (or inside `&(...)`): var,
        struct var, p.field, r.field, self, self.field."""
        name_tok = self.expect("ID")
        name = name_tok[1]
        if name == "self":
            if self.self_info is None:
                raise Rt2Sa3Error("SelfUnsupported", name_tok[2],
                                  "self")
            sname, skind, _fields = self.self_info
            if self.accept("."):
                field = self.expect("ID")
                if field[1] not in [f for f, _ in
                                    self.structs[sname]]:
                    raise Rt2Sa3Error(
                        "StructUnknownField", field[2],
                        f"{sname}.{field[1]}")
                return {"form": "scalar", "sname": None,
                        "root": ("self",),
                        "target": ("selffield", field[1]),
                        "mut_ok": skind != "ref",
                        "through": "__rt_self_borrow",
                        "syntax_mut": mut, "forward": False,
                        "temp": False}
            return {"form": "struct", "sname": sname,
                    "root": ("self",), "target": ("self",),
                    "mut_ok": skind in ("value", "refmut"),
                    "through": "__rt_self_borrow",
                    "syntax_mut": mut, "forward": False,
                    "temp": False}
        marker, info = self.lookup_ref(name)
        if marker is not None and self.peek()[0] == ".":
            self.ref_usable(name, marker, info, name_tok[2])
            if info["kind"] not in ("refstruct",
                                    "refmutstruct"):
                raise Rt2Sa3Error(
                    "BorrowTypeMismatch", name_tok[2],
                    f"{name} is a scalar reference")
            self.next()
            field = self.expect("ID")
            sname = info["sname"]
            if field[1] not in [f for f, _ in
                                self.structs[sname]]:
                raise Rt2Sa3Error("StructUnknownField", field[2],
                                  f"{sname}.{field[1]}")
            target = info["target"]
            if target[0] == "struct":
                ftarget = ("field", target[1], field[1])
            elif target[0] == "self":
                ftarget = ("selffield", field[1])
            elif target[0] == "fields":
                ftarget = ("fieldlocal", target[1][field[1]],
                           None, 0)
            else:  # ptrfields
                off = [f for f, _ in
                       self.structs[sname]].index(field[1]) * 8
                ftarget = ("fieldlocal", target[2][field[1]],
                           target[1], off)
            return {"form": "scalar", "sname": None,
                    "root": info["root"], "target": ftarget,
                    "mut_ok": info["mut_borrow"],
                    "through": marker, "syntax_mut": mut,
                    "forward": False, "temp": False}
        if marker is not None:
            raise Rt2Sa3Error(
                "BorrowNestedUnsupported", name_tok[2],
                f"&{name}: reference to a reference; use "
                f"&*{name} or pass {name} itself")
        self._check_capture_place(name, name_tok[2])
        self.check_for_scope(name, name_tok[2])
        found, vty = self.lookup_var(name)
        emitted = self.lookup_local(name)
        if self.peek()[0] == ".":
            if vty is None:
                raise Rt2Sa3Error(
                    "BorrowPlaceUnsupported", name_tok[2],
                    f"&{name}.field: not a struct place")
            self.next()
            field = self.expect("ID")
            if field[1] not in [f for f, _ in
                                self.structs[vty]]:
                raise Rt2Sa3Error("StructUnknownField", field[2],
                                  f"{vty}.{field[1]}")
            return {"form": "scalar", "sname": None,
                    "root": self.root_of(name),
                    "target": ("field", emitted or name,
                               field[1]),
                    "mut_ok": bool(self.binding_mut_of(name)),
                    "through": None, "syntax_mut": mut,
                    "forward": False, "temp": False}
        if vty is not None:
            return {"form": "struct", "sname": vty,
                    "root": self.root_of(name),
                    "target": ("struct", emitted or name),
                    "mut_ok": bool(self.binding_mut_of(name)),
                    "through": None, "syntax_mut": mut,
                    "forward": False, "temp": False}
        if emitted is not None and (
                emitted in self.tuples or
                emitted in self.arrays or
                emitted in self.payloads or
                emitted in self.vecs or
                emitted in self.nested or
                emitted in self.conts or
                emitted in self.strings or
                emitted in self.closure_defs):
            raise Rt2Sa3Error(
                "BorrowPlaceUnsupported", name_tok[2],
                f"&{name}: container borrow not modelled")
        if emitted is None and name not in self.consts and \
                name not in self.variant_of:
            raise Rt2Sa3Error(
                "BorrowPlaceUnsupported", name_tok[2],
                f"&{name}: unknown place")
        if name in self.variant_of and emitted is None:
            return {"form": "scalar", "sname": None,
                    "root": None, "target": ("value", name),
                    "mut_ok": False, "through": None,
                    "syntax_mut": mut, "forward": False,
                    "temp": True}
        return {"form": "scalar", "sname": None,
                "root": self.root_of(name),
                "target": ("var", emitted or name),
                "mut_ok": bool(self.binding_mut_of(name)),
                "through": None, "syntax_mut": mut,
                "forward": False, "temp": False}

    def _frame_borrow_check(self, frame, place, borrow_mut,
                            line, fname):
        """Overlap of this borrow arg with earlier borrow args
        / the receiver in the same call, and with live lexical
        borrows (forwarding through the live borrow itself is
        the one exemption)."""
        root = place["root"]
        if root is not None:
            for oroot, omut in frame["roots"]:
                if self._root_eq(oroot, root) and \
                        (borrow_mut or omut):
                    raise Rt2Sa3Error(
                        "BorrowAliasUnsupported", line,
                        f"{fname}: overlapping borrows of the "
                        "same place in one call")
            self.borrow_conflict(root, borrow_mut, line,
                                 exempt=place["through"],
                                 what=fname)
            frame["roots"].append((root, borrow_mut))

    def _frame_read_check(self, frame, old_names, new_lines,
                          texts, line, fname):
        if not old_names:
            return
        hay = "\n".join(new_lines + list(texts))
        for name in old_names:
            if re.search(rf"\b{re.escape(name)}\b", hay):
                raise Rt2Sa3Error(
                    "BorrowAliasUnsupported", line,
                    f"{fname}: place read after a &mut borrow "
                    "of it in the same call")

    def borrow_arg_slots(self, pre, want, line, fname, frame):
        """Parse one borrow argument for a ref-kind param;
        return (hoisted slot texts, writeback lines to run
        after the call). &T = value slot, &P = field slots,
        &mut = ptr slot (forwarded ptr, or caller buffer with
        load-writeback after the call)."""
        place = self.parse_borrow_operand(pre, line, fname)
        if self.peek()[0] not in (",", ")"):
            raise Rt2Sa3Error(
                "BorrowEscapeUnsupported", self.peek()[2],
                f"{fname}: borrow used as a value operand")
        want_mut = want[0] in ("refmut", "refmutstruct")
        want_form = "struct" if want[0] in (
            "refstruct", "refmutstruct") else "scalar"
        if place["form"] != want_form or \
                (want_form == "struct" and want[1] is not None and
                 place["sname"] != want[1]):
            raise Rt2Sa3Error(
                "BorrowTypeMismatch", line,
                f"{fname}: expected "
                f"{'&mut ' if want_mut else '&'}"
                f"{want[1] if want_form == 'struct' else 'T'}")
        if want_mut and not place["syntax_mut"]:
            raise Rt2Sa3Error(
                "BorrowTypeMismatch", line,
                f"{fname}: &mut parameter needs &mut place")
        borrow_mut = place["syntax_mut"]
        if borrow_mut and not place["mut_ok"]:
            raise Rt2Sa3Error(
                "BorrowMutImmutableUnsupported", line,
                f"{fname}: &mut borrow of an immutable place")
        self._frame_borrow_check(frame, place, borrow_mut,
                                 line, fname)
        target = place["target"]
        if not want_mut:
            if want_form == "scalar":
                slots = [self.scalar_read(pre, target)]
            else:
                slots = self.struct_fields_read(
                    pre, target, place["sname"])
            return self.hoist_args(pre, slots), [], set(), place
        # &mut: ptr slot + writeback (none when forwarding)
        if want_form == "scalar":
            if target[0] == "ptr":
                return [target[1]], [], \
                    self.place_read_names(place), place
            buf = self.fresh()
            pre.append(f"let {buf} = stack_alloc 8")
            val = self.scalar_read(pre, target)
            if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|-?\d+",
                                val.strip().strip("()")):
                tmp = self.fresh()
                pre.append(f"let {tmp} = {val}")
                val = tmp
            else:
                val = val.strip().strip("()")
            pre.append(f"store {buf}+0, {val} as i64")
            wb_pre, load = [], self.fresh()
            wb = [f"let {load} = load {buf}+0 as i64"]
            wb += self.scalar_write_lines(
                wb_pre, target, load, "=", line)
            return [buf], wb[:1] + wb_pre + wb[1:], \
                self.place_read_names(place), place
        sname = place["sname"]
        fields = [f for f, _ in self.structs[sname]]
        if target[0] == "ptrfields":
            ptr, locals_ = target[1], target[2]
            wb = [f"{locals_[f]} = load {ptr}+{i * 8} as i64"
                  for i, f in enumerate(fields)]
            return [ptr], wb, self.place_read_names(place), place
        if target[0] == "self" and \
                self.self_info[1] == "refmut":
            wb = [f"{self.self_info[2][f]} = "
                  f"load {self.self_ptr}+{i * 8} as i64"
                  for i, f in enumerate(fields)]
            return [self.self_ptr], wb, \
                self.place_read_names(place), place
        buf = self.fresh()
        pre.append(f"let {buf} = stack_alloc {len(fields) * 8}")
        vals = self.struct_fields_read(pre, target, sname)
        for i, v in enumerate(vals):
            if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|-?\d+",
                                v.strip().strip("()")):
                tmp = self.fresh()
                pre.append(f"let {tmp} = {v}")
                v = tmp
            else:
                v = v.strip().strip("()")
            pre.append(f"store {buf}+{i * 8}, {v} as i64")
        wb = []
        for i, f in enumerate(fields):
            load = self.fresh()
            wb.append(f"let {load} = load {buf}+{i * 8} as i64")
            wb_pre = []
            lines = self.struct_field_write_lines(
                wb_pre, target, sname, f, load, "=", line)
            wb += wb_pre + lines
        return [buf], wb, self.place_read_names(place), place

    def receiver_borrow_slots(self, pre, place, line, fname,
                              frame):
        """&mut self receiver slots/writeback for a place that
        is already known (struct var / refstruct / self)."""
        want = ("refmutstruct", place["sname"])
        # reuse borrow_arg_slots' tail by faking the operand:
        # place is pre-parsed, so run its checks inline here
        if not place["mut_ok"]:
            raise Rt2Sa3Error(
                "BorrowMutImmutableUnsupported", line,
                f"{fname}: &mut self on an immutable receiver")
        self._frame_borrow_check(frame, place, True, line,
                                 fname)
        target, sname = place["target"], place["sname"]
        fields = [f for f, _ in self.structs[sname]]
        if target[0] == "ptrfields":
            ptr, locals_ = target[1], target[2]
            return [ptr], [
                f"{locals_[f]} = load {ptr}+{i * 8} as i64"
                for i, f in enumerate(fields)]
        if target[0] == "self" and \
                self.self_info[1] == "refmut":
            return [self.self_ptr], [
                f"{self.self_info[2][f]} = "
                f"load {self.self_ptr}+{i * 8} as i64"
                for i, f in enumerate(fields)]
        buf = self.fresh()
        pre.append(f"let {buf} = stack_alloc {len(fields) * 8}")
        vals = self.struct_fields_read(pre, target, sname)
        for i, v in enumerate(vals):
            if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|-?\d+",
                                v.strip().strip("()")):
                tmp = self.fresh()
                pre.append(f"let {tmp} = {v}")
                v = tmp
            else:
                v = v.strip().strip("()")
            pre.append(f"store {buf}+{i * 8}, {v} as i64")
        wb = []
        for i, f in enumerate(fields):
            load = self.fresh()
            wb.append(f"let {load} = load {buf}+{i * 8} as i64")
            wb_pre = []
            lines = self.struct_field_write_lines(
                wb_pre, target, sname, f, load, "=", line)
            wb += wb_pre + lines
        return [buf], wb

    def qualified_receiver(self, pre, self_kind, sname, line,
                           fname, frame):
        """Receiver argument of P::m(recv, ...) / Trait::m(recv,
        ...): &mut place for &mut self, &place or plain place
        for &self, plain place for value self. sname None =
        trait form, struct picked by the receiver. Returns
        (hoisted slots, writeback lines, struct name). Cursor
        is just past the opening '('."""
        if self_kind == "refmut":
            slots, wb, _names, place = self.borrow_arg_slots(
                pre, ("refmutstruct", sname), line, fname, frame)
            return slots, wb, place["sname"]
        if self.peek()[0] == "&":
            if self_kind == "value":
                raise Rt2Sa3Error(
                    "BorrowTypeMismatch", line,
                    f"{fname}: value self receiver is not a "
                    "borrow")
            slots, wb, _names, place = self.borrow_arg_slots(
                pre, ("refstruct", sname), line, fname, frame)
            return slots, wb, place["sname"]
        t = self.peek()
        if t[0] == "ID" and self.peek(1)[0] in (",", ")"):
            marker, info = self.lookup_ref(t[1])
            if marker is not None and info["kind"] in (
                    "refstruct", "refmutstruct"):
                if sname is not None and \
                        info["sname"] != sname:
                    raise Rt2Sa3Error(
                        "MethodReceiverUnsupported", t[2], t[1])
                if self_kind == "value":
                    raise Rt2Sa3Error(
                        "BorrowValueUnsupported", t[2],
                        f"{fname}: value self from a borrow")
                self.next()
                self.ref_usable(t[1], marker, info, t[2])
                place = {"root": info["root"],
                         "through": marker}
                self._frame_borrow_check(frame, place, False,
                                         line, fname)
                slots = self.hoist_args(
                    pre, self.struct_fields_read(
                        pre, info["target"], info["sname"]))
                return slots, [], info["sname"]
        recv_e = self.expr(pre)
        self.check_scalar(recv_e, line, "method receiver")
        recv = recv_e.strip().strip("()")
        is_self = recv == "__rt_self" and \
            self.self_info is not None
        ty = self.self_info[0] if is_self else self.ty_of(recv)
        if ty is None or (sname is not None and ty != sname):
            raise Rt2Sa3Error("MethodReceiverUnsupported", line,
                              recv)
        if is_self and self_kind == "value" and \
                self.self_info[1] == "ref":
            raise Rt2Sa3Error(
                "BorrowValueUnsupported", line,
                f"{fname}: value self receiver is &self")
        place = {"root": ("self",) if is_self else
                 self.base_root.get(recv, ("base", recv)),
                 "through": "__rt_self_borrow" if is_self
                 else None}
        self._frame_borrow_check(
            frame, place, self_kind == "value", line, fname)
        target = ("self",) if is_self else ("struct", recv)
        slots = self.hoist_args(
            pre, self.struct_fields_read(pre, target, ty))
        return slots, [], ty

    def _unique_name(self, base):
        cand, k = base, 1
        while cand in self.all_ids:
            k += 1
            cand = f"{base}_{k}"
        return cand

    def bind_ref_param(self, name, line, pmut, kind, pty,
                       params, prologue):
        """Bind a reference parameter (fn or closure): &T value
        slot, &P field slots, &mut T / &mut P ptr slot with
        cached field locals for the struct form."""
        marker = self.new_ref_marker()
        root = ("param", marker)
        mut_borrow = kind in ("refmut", "refmutstruct")
        if kind == "ref":
            local = self._unique_name(f"__rt_rv_{name}")
            params.append(f"{local}: {pty}")
            target, sname = ("value", local), None
        elif kind == "refmut":
            ptr = self._unique_name(f"__rt_rp_{name}")
            params.append(f"{ptr}: ptr")
            target, sname = ("ptr", ptr), None
        elif kind == "refstruct":
            locals_ = {}
            for f, _ in self.structs[pty]:
                pname = self._unique_name(
                    f"__rt_rp_{name}_{f}")
                params.append(f"{pname}: i64")
                locals_[f] = pname
            target, sname = ("fields", locals_), pty
        else:  # refmutstruct
            ptr = self._unique_name(f"__rt_rp_{name}")
            params.append(f"{ptr}: ptr")
            locals_ = {}
            for i, (f, _) in enumerate(self.structs[pty]):
                local = self._unique_name(
                    f"__rt_rv_{name}_{f}")
                locals_[f] = local
                prologue.append(
                    f" let mut {local} = load {ptr}+{i * 8} "
                    "as i64")
            target, sname = ("ptrfields", ptr, locals_), pty
        info = {"kind": kind, "sname": sname,
                "mut_borrow": mut_borrow, "bind_mut": pmut,
                "root": root, "target": target, "moved": False,
                "name": name}
        self.bind_ref(name, line, marker, info)
        self.register_borrow(root, mut_borrow, marker)
        return marker

    def _borrow_kind_for(self, place, annot, line, what):
        """Ref kind for a let/assign borrow operand, checking
        the annotation (shared annotation accepts a &mut
        operand by coercion; &mut annotation does not accept
        a shared operand)."""
        form = place["form"]
        if annot is not None and annot[0] in REF_KINDS:
            want_form = "struct" if annot[0] in (
                "refstruct", "refmutstruct") else "scalar"
            if form != want_form or (
                    want_form == "struct" and
                    place["sname"] != annot[1]):
                raise Rt2Sa3Error(
                    "BorrowTypeMismatch", line,
                    f"{what}: borrow type mismatch")
            if annot[0] in ("refmut", "refmutstruct") and \
                    not place["syntax_mut"]:
                raise Rt2Sa3Error(
                    "BorrowTypeMismatch", line,
                    f"{what}: &mut annotation needs &mut place")
            return annot[0]
        if annot is not None:
            raise Rt2Sa3Error(
                "BorrowTypeMismatch", line,
                f"{what}: borrow bound to a non-reference "
                "annotation")
        if form == "struct":
            return "refmutstruct" if place["syntax_mut"] \
                else "refstruct"
        return "refmut" if place["syntax_mut"] else "ref"

    def _materialise_borrow_temp(self, pre, place):
        if place["temp"] and place["form"] == "scalar":
            tmp = self.fresh()
            pre.append(f"let {tmp} = {place['target'][1]}")
            place = dict(place, target=("var", tmp),
                         root=("temp", tmp))
        return place

    def borrow_bind_lines(self, pad, name, line, mut, annot):
        """let [mut] r [: &T] = &place / &mut place / s / &*s;
        direct alias binding, lexically registered."""
        pre = []
        place = self.parse_borrow_operand(pre, line, name)
        if self.peek()[0] != ";":
            raise Rt2Sa3Error(
                "BorrowEscapeUnsupported", self.peek()[2],
                f"{name}: borrow used as a value operand")
        self.expect(";")
        kind = self._borrow_kind_for(place, annot, line, name)
        if place["syntax_mut"] and not place["mut_ok"]:
            raise Rt2Sa3Error(
                "BorrowMutImmutableUnsupported", line,
                f"{name}: &mut borrow of an immutable place")
        marker = self.new_ref_marker()
        if place["forward"] and place["syntax_mut"]:
            # move of a &mut reference: source dies, the live
            # borrow registration transfers to the new binding
            old = self.refs[place["through"]]
            if old["kind"] != kind:
                raise Rt2Sa3Error(
                    "BorrowTypeMismatch", line,
                    f"{name}: moved reference kind mismatch")
            info = dict(old, bind_mut=mut, name=name,
                        moved=False)
            self.bind_ref(name, line, marker, info)
            old["moved"] = True
            for entry in self.live_borrows:
                if entry["marker"] == place["through"]:
                    entry["marker"] = marker
                    entry["scope"] = self.scopes[-1]
            return [pad + l for l in pre]
        self.borrow_conflict(place["root"],
                             place["syntax_mut"], line,
                             what=name)
        place = self._materialise_borrow_temp(pre, place)
        info = {"kind": kind, "sname": place["sname"],
                "mut_borrow": kind in ("refmut",
                                       "refmutstruct"),
                "bind_mut": mut, "root": place["root"],
                "target": place["target"], "moved": False,
                "name": name}
        self.bind_ref(name, line, marker, info)
        self.register_borrow(place["root"],
                             info["mut_borrow"], marker)
        return [pad + l for l in pre]

    def borrow_assign_lines(self, pad, name, line, marker,
                            info):
        """r = &place / s; retarget a mut reference binding."""
        if not info["bind_mut"]:
            raise Rt2Sa3Error(
                "ImmutableAssign", line,
                f"{name}: reference binding is immutable; "
                f"use let mut {name}")
        pre = []
        place = self.parse_borrow_operand(pre, line, name)
        if self.peek()[0] != ";":
            raise Rt2Sa3Error(
                "BorrowEscapeUnsupported", self.peek()[2],
                f"{name}: borrow used as a value operand")
        self.expect(";")
        kind = self._borrow_kind_for(
            place, (info["kind"], info["sname"]), line, name)
        if place["syntax_mut"] and not place["mut_ok"]:
            raise Rt2Sa3Error(
                "BorrowMutImmutableUnsupported", line,
                f"{name}: &mut borrow of an immutable place")
        if place["forward"] and place["syntax_mut"]:
            old = self.refs[place["through"]]
            if old["kind"] != kind:
                raise Rt2Sa3Error(
                    "BorrowTypeMismatch", line,
                    f"{name}: moved reference kind mismatch")
            old["moved"] = True
            self.live_borrows = [
                e for e in self.live_borrows
                if e["marker"] != place["through"]]
        else:
            self.borrow_conflict(place["root"],
                                 place["syntax_mut"], line,
                                 exempt=marker, what=name)
        place = self._materialise_borrow_temp(pre, place)
        info["target"] = place["target"]
        info["root"] = place["root"]
        info["moved"] = False
        for entry in self.live_borrows:
            if entry["marker"] == marker:
                entry["root"] = place["root"]
        return [pad + l for l in pre]

    def bind_lines(self, pad, kw, name, pre, e):
        """`kw name = e` with call-hoist pre-lines; a bare call temp is
        renamed in place (copying it trips SA UseAfterMove, REJECTS.md)."""
        if pre and re.fullmatch(r"__rt_t\d+", e) and \
           pre[-1].startswith(f"let {e} = "):
            pre = pre[:-1] + [f"{kw} {name} = " + pre[-1][len(e) + 7:]]
            return [pad + l for l in pre]
        return [pad + l for l in pre] + [f"{pad}{kw} {name} = {e}"]

    def assign_lines(self, pad, target, pre, e):
        """Bare `target = e`, same call-temp rename as bind_lines."""
        if pre and re.fullmatch(r"__rt_t\d+", e) and \
           pre[-1].startswith(f"let {e} = "):
            pre = pre[:-1] + [f"{target} = " + pre[-1][len(e) + 7:]]
            return [pad + l for l in pre]
        return [pad + l for l in pre] + [f"{pad}{target} = {e}"]

    # ---------- expressions: returns sa3 expr text, hoisting calls
    # into pre-statements appended to `pre` (list of sa3 lines).
    # ---------- batch8 fam-std: std::mem surface
    def _mem_path_ahead(self):
        """At std::mem::X / core::mem::X / mem::X (mem not a
        local binding/type)? Returns the assoc name or None."""
        toks, i = self.toks, self.i
        if toks[i][0] != "ID" or self.lookup_local(toks[i][1]):
            return None
        segs = [toks[i][1]]
        j = i
        while toks[j + 1][0] == "::" and toks[j + 2][0] == "ID":
            segs.append(toks[j + 2][1]); j += 2
        if segs[:-1] in (["std", "mem"], ["core", "mem"]) or \
                (segs[:-1] == ["mem"] and "mem" not in self.structs
                 and "mem" not in self.enums
                 and "mem" not in self.aliases):
            return segs[-1]
        return None

    def _ordering_path_ahead(self):
        """At std::cmp::Ordering::Less (etc.)? Returns the
        variant name or None. The std path means std Ordering
        even when the file shadows the bare name."""
        toks, i = self.toks, self.i
        if toks[i][0] != "ID" or self.lookup_local(toks[i][1]):
            return None
        segs = [toks[i][1]]
        j = i
        while toks[j + 1][0] == "::" and toks[j + 2][0] == "ID":
            segs.append(toks[j + 2][1]); j += 2
        if segs[:-1] in (["std", "cmp", "Ordering"],
                         ["core", "cmp", "Ordering"]):
            return segs[-1]
        return None

    def _mem_place(self, pre, line, what):
        """Parse the &mut scalar place argument of a mem call;
        cursor is inside the parens. Loud on a missing &mut,
        an immutable place, a struct/aggregate/float place."""
        t = self.peek()
        if t[0] != "&" and not (t[0] == "ID" and
                                self.lookup_ref(t[1])[0]):
            raise Rt2Sa3Error(
                "Mem" + what + "Unsupported", line,
                f"mem::{what.lower()} wants &mut place")
        place = self.parse_borrow_operand(pre, line,
                                          "mem::" + what.lower())
        if place["form"] != "scalar" or place["temp"]:
            raise Rt2Sa3Error(
                "Mem" + what + "Unsupported", line,
                "only a scalar place (var / field / self.field "
                "/ &mut forwarding) is modelled")
        if not place["syntax_mut"] and not place["forward"]:
            raise Rt2Sa3Error(
                "Mem" + what + "Unsupported", line,
                f"mem::{what.lower()} wants &mut place, got &")
        if not place["mut_ok"]:
            raise Rt2Sa3Error(
                "BorrowMutImmutableUnsupported", line,
                f"mem::{what.lower()} on an immutable place")
        if place["target"][0] == "var" and \
                place["target"][1] in self.float_texts:
            raise Rt2Sa3Error(
                "Mem" + what + "Unsupported", line,
                "float place not modelled")
        self.borrow_conflict(place["root"], True, line,
                             exempt=place["through"],
                             what="mem::" + what.lower())
        return place

    def _duration_compound(self, pre, base, op, line):
        """d += e / d -= e (Duration rhs) and d *= n / d /= n
        (scalar rhs); cursor at the rhs. Traps match the
        binop: negative/overflow never wraps."""
        if not self.agg_mut.get(base, False):
            raise Rt2Sa3Error("ImmutableAssign", line,
                              "compound assign on immutable "
                              "Duration")
        if op in ("+=", "-="):
            _k, slots = self.cont_value_slots(
                pre, line, "Duration compound assign",
                want="duration")
            other = slots[0]
            if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*",
                                other):
                tmp = self.fresh()
                pre.append(f"let {tmp} = ({other}) + 0")
                other = tmp
            res = self.fresh()
            pre.append(
                f"let {res} = {base}_0 {op[0]} {other}")
            self.trap_if(pre, f"{res} < 0")
            pre.append(f"{base}_0 = {res} + 0")
            return
        e = self.expr(pre)
        self.check_scalar_text(e, line)
        nv = self.fresh()
        pre.append(f"let {nv} = ({e}) + 0")
        self.trap_if(pre, f"{nv} < 0")
        res = self.fresh()
        if op == "*=":
            pre.append(f"let {res} = {base}_0 * {nv}")
            self.trap_if(pre, f"({nv} > 0) & ({res} < 0)")
        else:
            self.trap_if(pre, f"{nv} == 0")
            pre.append(f"let {res} = {base}_0 / {nv}")
        pre.append(f"{base}_0 = {res} + 0")

    def _mem_call(self, pre, stmt=False):
        """std::mem::replace/swap/take/size_of/align_of at the
        cursor (path form or a bare use-imported name). Returns
        scalar text; swap is statement-only (unit)."""
        line = self.peek()[2]
        assoc = self._mem_path_ahead()
        if assoc is not None:
            while True:
                seg = self.next()
                if seg[1] == assoc:
                    break
                self.expect("::")
        else:
            assoc = self.next()[1]  # bare imported name
        if assoc in ("size_of", "align_of"):
            return self._mem_size_of(assoc, line)
        if assoc == "size_of_val":
            raise Rt2Sa3Error("MemSizeOfValUnsupported", line,
                              "size_of_val not modelled")
        if assoc == "drop":
            raise Rt2Sa3Error("MemDropUnsupported", line,
                              "mem::drop not modelled")
        if assoc not in ("replace", "swap", "take"):
            raise Rt2Sa3Error("MemUnsupported", line,
                              f"std::mem::{assoc}")
        if assoc == "swap" and not stmt:
            raise Rt2Sa3Error(
                "MemSwapValueUnsupported", line,
                "mem::swap is a statement, not a value")
        self.expect("(")
        if assoc == "swap":
            p1 = self._mem_place(pre, line, "Swap")
            self.expect(",")
            p2 = self._mem_place(pre, line, "Swap")
            self.accept(",")
            self.expect(")")
            if p1["root"] is not None and \
                    self._root_eq(p1["root"], p2["root"]):
                t1, t2 = p1["target"], p2["target"]
                disjoint = t1[0] in ("field", "selffield") and \
                    t2[0] in ("field", "selffield") and \
                    t1[-1] != t2[-1]
                if not disjoint:
                    raise Rt2Sa3Error(
                        "BorrowAliasUnsupported", line,
                        "mem::swap of a place with itself / "
                        "overlapping places")
            old1 = self.fresh()
            pre.append(
                f"let {old1} = {self.scalar_read(pre, p1['target'])}")
            old2 = self.fresh()
            pre.append(
                f"let {old2} = {self.scalar_read(pre, p2['target'])}")
            pre += self.scalar_write_lines(
                pre, p1["target"], old2, "=", line)
            pre += self.scalar_write_lines(
                pre, p2["target"], old1, "=", line)
            return "(0)"
        place = self._mem_place(
            pre, line, "Replace" if assoc == "replace" else "Take")
        old = self.fresh()
        pre.append(
            f"let {old} = {self.scalar_read(pre, place['target'])}")
        if assoc == "take":
            self.accept(",")
            self.expect(")")
            pre += self.scalar_write_lines(
                pre, place["target"], "0", "=", line)
            return f"({old} + 0)"
        self.expect(",")
        # the &mut borrow is live while the value evaluates:
        # reading the place in the value is the Rust borrow
        # error it is, never a stale read
        entry = {"root": place["root"], "mut": True,
                 "scope": self.scopes[-1] if self.scopes else None,
                 "marker": "__rt_mem_borrow"}
        if place["root"] is not None and self.scopes:
            self.live_borrows.append(entry)
        try:
            e = self.expr(pre)
        finally:
            if entry in self.live_borrows:
                self.live_borrows.remove(entry)
        self.accept(",")
        self.expect(")")
        if self.float_of(e) is not None or \
                self.is_string_text(e) is not None:
            raise Rt2Sa3Error(
                "MemReplaceUnsupported", line,
                "only a scalar replacement value is modelled")
        self.check_scalar_text(e, line)
        val = self.fresh()
        pre.append(f"let {val} = ({e}) + 0")
        pre += self.scalar_write_lines(
            pre, place["target"], val, "=", line)
        return f"({old} + 0)"

    def _mem_size_of(self, assoc, line):
        """size_of::<T>() / align_of::<T>() from the scalar
        width table; aggregate layouts are loud, never guessed
        from the flat slot model."""
        err = "StdSizeOfUnsupported" if assoc == "size_of" \
            else "StdAlignOfUnsupported"
        if self.peek()[0] != "::" or self.peek(1)[0] != "<":
            raise Rt2Sa3Error(err, line,
                              f"{assoc} wants ::<T>()")
        self.next(); self.next()
        vals, depth = [], 1
        while True:
            t = self.next()
            if t[0] == "EOF":
                raise Rt2Sa3Error(err, line, "unterminated <T>")
            if t[0] == "<":
                depth += 1
            elif t[0] == ">":
                depth -= 1
                if depth == 0:
                    break
            elif t[0] == ">>":
                depth -= 2
                if depth <= 0:
                    if depth < 0:
                        raise Rt2Sa3Error(err, line, ">> in <T>")
                    break
                vals.append(">")
                continue
            vals.append(t[1])
        self.expect("("); self.expect(")")
        size, align = self._type_width(vals, err, line)
        return str(size if assoc == "size_of" else align)

    def _type_width(self, vals, err, line):
        """(size, align) of a scalar/reference/array type token
        list, or the loud reject."""
        if vals == ["(", ")"]:
            return 0, 1
        if vals and vals[0] == "&":
            return 8, 8
        if len(vals) >= 2 and vals[0] == "*" and \
                vals[1] in ("const", "mut"):
            return 8, 8
        if vals and vals[0] == "[" and vals[-1] == "]" and \
                ";" in vals:
            semi = vals.index(";")
            inner, count = vals[1:semi], vals[semi + 1:-1]
            if len(count) == 1 and count[0].isdigit():
                es, ea = self._type_width(inner, err, line)
                return es * int(count[0]), ea
            raise Rt2Sa3Error(err, line,
                              "array length not a literal")
        if len(vals) == 1:
            name = self._resolve_alias(vals[0])
            if name == "Ordering" and self.ordering_builtin:
                return 1, 1
            if name in SIZE_OF:
                w = SIZE_OF[name]
                return w, w
        raise Rt2Sa3Error(
            err, line,
            " ".join(vals) + ": aggregate/std layout not "
            "modelled; only scalar/reference/array widths")

    def expr(self, pre, min_prec=0, stop_range=False):
        lhs = self.unary(pre)
        # rt precedence: || loosest, then &&, then comparison, then
        # bitwise (& tighter than ^ tighter than |, all tighter than
        # comparison: `a & b == 0` is `(a & b) == 0`), shift, add, mul.
        prec = {"||": 0, "&&": 1, "==": 2, "!=": 2, "<": 3, "<=": 3,
                ">": 3, ">=": 3, "|": 4, "^": 5, "&": 6, "<<": 7,
                ">>": 7, "+": 8, "-": 8, "*": 9, "/": 9, "%": 9}
        while True:
            t = self.peek()
            if t[0] in ("&&", "||") and prec[t[0]] >= min_prec:
                op = self.next()[0]
                self.sc_count += 1
                # rhs pre-statements go in a SEPARATE list: they must
                # only execute when lhs does not decide the result.
                # lhs itself is already evaluated (its calls are in
                # `pre`, its pure text is read once into res).
                rhs_pre = []
                rhs = self.expr(rhs_pre, prec[op] + 1)
                if self.is_string_text(lhs) or \
                        self.is_string_text(rhs):
                    raise Rt2Sa3Error("StringCondUnsupported",
                                      t[2], op)
                if self.float_of(lhs) is not None or \
                        self.float_of(rhs) is not None:
                    raise Rt2Sa3Error("FloatCondUnsupported",
                                      t[2], op)
                self.reject_agg_scalar(lhs, t[2], op)
                self.reject_agg_scalar(rhs, t[2], op)
                res = self.fresh()
                pre.append(f"let mut {res} = (({lhs}) != 0)")
                guard = f"{res} != 0" if op == "&&" else f"{res} == 0"
                pre.append(f"if {guard} {{")
                pre += [" " + l for l in rhs_pre]
                pre.append(f" {res} = (({rhs}) != 0)")
                pre.append("}")
                lhs = res
                continue
            if t[0] == "?":
                raise Rt2Sa3Error("TryUnsupported", t[2])
            if t[0] in ("..", "..="):
                if stop_range:
                    return lhs
                raise Rt2Sa3Error("RangeUnsupported", t[2],
                                  "range only as for iterable")
            if t[0] == ".":
                if self.stop_at_bytes and self.peek(1)[0] == "ID" \
                        and self.peek(1)[1] in ("bytes",
                                                "as_bytes"):
                    return lhs
                # x.foo::<T>() / x.foo<T>() are generic instantiations,
                # name them so, not plain method access
                if self.peek(1)[0] == "ID" and self.peek(2)[0] == "::" \
                        and self.peek(3)[0] == "<":
                    raise Rt2Sa3Error("TurbofishUnsupported", t[2],
                                      self.peek(1)[1] + "::<...>")
                if self.peek(1)[0] == "ID" and \
                        self.peek(2)[0] in ("<", "<<") and \
                        self.generic_call_ahead(self.i + 2):
                    raise Rt2Sa3Error("GenericUnsupported", t[2],
                                      self.peek(1)[1] + "<...>")
                raise Rt2Sa3Error("MethodOrFieldUnsupported", t[2])
            if t[0] == "[":
                raise Rt2Sa3Error("IndexUnsupported", t[2])
            if t[0] == "ID" and t[1] == "as":
                # `as` binds tighter than * / % (Rust precedence);
                # lhs here is already a unary operand.
                if self.is_string_text(lhs):
                    raise Rt2Sa3Error("StringCastUnsupported",
                                      t[2], "string as ...")
                self.next()
                lhs = self.cast(pre, lhs)
                continue
            if t[0] not in prec or prec[t[0]] < min_prec:
                return lhs
            op = self.next()[0]
            if self.is_string_text(lhs) and op in ("==", "!=", "+") \
                    and self.peek()[0] == "&" and \
                    self._str_ahead_at(self.i + 1):
                self.next()  # &str operand: flat copy, & is erased
            if op in ("<", "<=", ">", ">=", "==", "!="):
                # comparison RHS may be a struct literal even in
                # a cond (batch7 demo-31 shape); the literal's own
                # braces are consumed exactly, block brace follows
                saved_nsl, self.no_struct_lit = \
                    self.no_struct_lit, False
                try:
                    rhs = self.expr(pre, prec[op] + 1,
                                    stop_range=stop_range)
                finally:
                    self.no_struct_lit = saved_nsl
            else:
                rhs = self.expr(pre, prec[op] + 1,
                                stop_range=stop_range)
            # batch8 fam-std operators: Duration arithmetic /
            # comparison on the nanosecond slot, Path/PathBuf
            # equality on the string slots. Every other std
            # flat-kind operand falls to reject_agg_scalar.
            lk = self.conts.get(lhs.strip().strip("()"))
            rk = self.conts.get(rhs.strip().strip("()"))
            if lk == "duration" or rk == "duration":
                lhs = self._duration_binop(
                    pre, op, lhs, rhs, lk, rk, t[2])
                continue
            if lk in ("path", "pathbuf") or \
                    rk in ("path", "pathbuf"):
                if op not in ("==", "!="):
                    raise Rt2Sa3Error(
                        "PathOpUnsupported", t[2],
                        f"Path {op} not modelled")
                lb0 = lhs.strip().strip("()")
                rb0 = rhs.strip().strip("()")
                lbase = lb0 if lk in ("path", "pathbuf") \
                    else self.is_string_text(lhs)
                rbase = rb0 if rk in ("path", "pathbuf") \
                    else self.is_string_text(rhs)
                if not lbase or not rbase:
                    raise Rt2Sa3Error(
                        "PathTypeMismatch", t[2],
                        f"{op} between Path and a non-path "
                        "value")
                eq = self.string_eq(pre, lbase, rbase)
                lhs = eq if op == "==" else f"({eq} == 0)"
                continue
            lb, rb = self.is_string_text(lhs), \
                self.is_string_text(rhs)
            if lb or rb:
                if op in ("==", "!="):
                    if not (lb and rb):
                        raise Rt2Sa3Error(
                            "StringTypeMismatch", t[2],
                            f"{op} between string and scalar")
                    if (self.strings[lb] == "bytes") != \
                            (self.strings[rb] == "bytes"):
                        raise Rt2Sa3Error(
                            "StringTypeMismatch", t[2],
                            f"{op} between byte string and str")
                    eq = self.string_eq(pre, lb, rb)
                    lhs = eq if op == "==" else f"({eq} == 0)"
                    continue
                if op == "+":
                    if not lb or self.strings[lb] != "String":
                        raise Rt2Sa3Error(
                            "StringConcatUnsupported", t[2],
                            "only String + &str concatenates")
                    if not rb:
                        raise Rt2Sa3Error(
                            "StringTypeMismatch", t[2],
                            "String + scalar")
                    self.check_string_kind(
                        "str", self.strings[rb], t[2], "concat")
                    tmp_base = self.copy_string(pre, lb, "String")
                    self.append_string(pre, tmp_base, rb, t[2])
                    lhs = tmp_base
                    continue
                raise Rt2Sa3Error("StringOpUnsupported", t[2], op)
            if self.float_of(lhs) is not None or \
                    self.float_of(rhs) is not None:
                lhs = self.float_binop(pre, op, lhs, rhs, t[2])
                continue
            lt, rt_ = self.ty_of(lhs), self.ty_of(rhs)
            if (lt is not None or rt_ is not None) and \
                    op in ("<", "<=", ">", ">=", "==", "!="):
                # derive(Ord/PartialOrd/Eq/PartialEq) struct cmp:
                # lexicographic over declaration-order fields
                # (fields are i64-class here, so field cmp is the
                # scalar cmp). No derive / type mismatch: loud.
                if lt is None or lt != rt_:
                    raise Rt2Sa3Error(
                        "StructValueInExprUnsupported", t[2], op)
                der = self.derives.get(lt, ())
                need = ("Ord", "PartialOrd") if op in (
                    "<", "<=", ">", ">=") else \
                    ("Ord", "PartialOrd", "Eq", "PartialEq")
                if not any(d in der for d in need):
                    raise Rt2Sa3Error(
                        "DeriveCmpUnsupported", t[2],
                        f"{lt} {op} needs #[derive({need[0]})]")
                lb = lhs.strip().strip("()")
                rb = rhs.strip().strip("()")
                lslots = self.struct_fields_read(
                    pre, ("self",) if lb == "__rt_self"
                    else ("struct", lb), lt)
                rslots = self.struct_fields_read(
                    pre, ("self",) if rb == "__rt_self"
                    else ("struct", rb), lt)
                sign, done = self.fresh(), self.fresh()
                pre.append(f"let mut {sign} = 0")
                pre.append(f"let mut {done} = 0")
                for a, b in zip(lslots, rslots):
                    pre.append(f"if {done} == 0 {{")
                    pre.append(f" if {a} < {b} {{")
                    pre.append(f"  {sign} = 0 - 1")
                    pre.append(f"  {done} = 1")
                    pre.append(" }")
                    pre.append(f" if {a} > {b} {{")
                    pre.append(f"  {sign} = 1")
                    pre.append(f"  {done} = 1")
                    pre.append(" }")
                    pre.append("}")
                lhs = f"({sign} {op} 0)"
                continue
            if lt is not None or rt_ is not None:
                raise Rt2Sa3Error("StructValueInExprUnsupported", t[2], op)
            if self.payload_of_text(lhs)[0] or \
                    self.payload_of_text(rhs)[0]:
                raise Rt2Sa3Error("PayloadValueUnsupported", t[2], op)
            self.reject_agg_scalar(lhs, t[2], op)
            self.reject_agg_scalar(rhs, t[2], op)
            lhs = f"{lhs} {op} {rhs}" if min_prec == 0 else \
                  f"({lhs} {op} {rhs})"

    def _duration_binop(self, pre, op, lhs, rhs, lk, rk, line):
        """Duration +,-,*,/ and comparisons (batch8). Negative
        or overflowing results trap, matching Rust's panic --
        never a wrap. Scalar operands only for * and /."""
        lb = lhs.strip().strip("()")
        rb = rhs.strip().strip("()")
        if op in ("<", "<=", ">", ">=", "==", "!="):
            if lk != "duration" or rk != "duration":
                raise Rt2Sa3Error(
                    "DurationTypeMismatch", line,
                    f"{op} between Duration and a non-Duration")
            return f"({lb}_0 {op} {rb}_0)"
        if op in ("+", "-"):
            if lk != "duration" or rk != "duration":
                raise Rt2Sa3Error(
                    "DurationOpUnsupported", line,
                    f"Duration {op} wants a Duration operand")
            res = self.fresh()
            pre.append(f"let {res} = {lb}_0 {op} {rb}_0")
            self.trap_if(pre, f"{res} < 0")
            return self.materialize_agg(
                pre, ("duration", "i64"), [res])
        if op in ("*", "/"):
            if lk != "duration" or rk is not None or \
                    self.is_string_text(rhs) is not None or \
                    self.float_of(rhs) is not None:
                raise Rt2Sa3Error(
                    "DurationOpUnsupported", line,
                    f"Duration {op} wants a scalar operand")
            self.check_scalar_text(rhs, line)
            nv = self.fresh()
            pre.append(f"let {nv} = ({rhs}) + 0")
            self.trap_if(pre, f"{nv} < 0")
            res = self.fresh()
            if op == "*":
                pre.append(f"let {res} = {lb}_0 * {nv}")
                self.trap_if(pre, f"({nv} > 0) & ({res} < 0)")
            else:
                self.trap_if(pre, f"{nv} == 0")
                pre.append(f"let {res} = {lb}_0 / {nv}")
            return self.materialize_agg(
                pre, ("duration", "i64"), [res])
        raise Rt2Sa3Error("DurationOpUnsupported", line,
                          f"Duration {op}")

    def cast(self, pre, lhs):
        """`lhs as T` already consumed `as`; parse T, return sa3 text.
        Every form is fully parenthesised so it is atomic as an
        operand. Identity keeps parens: `let y = (x)` expands to
        `y = add x, 0`, avoiding the SA copy/move trap on call
        temporaries (see REJECTS.md)."""
        self.reject_agg_scalar(lhs, self.peek()[2], "as")
        t = self.next()
        if t[0] == "&":
            raise Rt2Sa3Error("CastReferenceUnsupported", t[2], "&T")
        if t[0] == "*":
            raise Rt2Sa3Error("CastPointerUnsupported", t[2], "*T")
        if t[0] != "ID":
            raise Rt2Sa3Error("CastUnsupported", t[2], repr(t[1]))
        name = t[1]
        if name in self.type_params:
            return f"({lhs})"
        while name in self.aliases:
            name = self.aliases[name]
        if self.peek()[0] in ("::", "<"):
            raise Rt2Sa3Error("CastUnsupported", t[2], name)
        lw = self.float_of(lhs)
        if name in CAST_FLOAT:
            if name in ("f16", "f128"):
                raise Rt2Sa3Error("FloatWidthUnsupported", t[2],
                                  name)
            if lw is not None:
                if lw == name:
                    return self.float_copy(pre, lhs)
                if lw == "flex":
                    if name == "f64":
                        self.float_texts[
                            self.float_core(lhs)] = "f64"
                        return self.float_core(lhs)
                    core = self.float_core(lhs)
                    if core in self.float_lits:
                        return self.float_emit(
                            pre, self._f32_literal_text(
                                self.float_lits[core]), "f32")
                    raise Rt2Sa3Error(
                        "CastFloat32Unsupported", t[2],
                        "runtime rounding to f32 is not in SA")
                if lw == "f32" and name == "f64":
                    tmp = self.float_copy(pre, lhs)
                    self.float_texts[tmp] = "f64"
                    return tmp
                raise Rt2Sa3Error(
                    "CastFloat32Unsupported", t[2],
                    "f64 as f32 needs runtime rounding SA "
                    "does not offer")
            if name == "f32":
                raise Rt2Sa3Error(
                    "CastFloat32Unsupported", t[2],
                    "integer as f32 needs runtime rounding SA "
                    "does not offer; cast via f64 literal")
            # integer -> f64: sitofp (all scalar words are the
            # i64 model; unsigned values above i64::MAX are not
            # distinguished, as everywhere in this transpiler)
            operand = lhs.strip()
            if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|-?\d+",
                                operand):
                operand = self.fresh()
                pre.append(f"let {operand} = {lhs}")
            return self.float_emit(pre, f"sitofp {operand}",
                                   "f64")
        if lw is not None:
            if name in CAST_IDENTITY or name == "bool" or \
                    name in CAST_MASK or name in CAST_SIGN:
                # float -> integer via fptosi, then the usual
                # width mask/sign/bool normalisation. Rust
                # saturates out-of-range float->int casts; SA
                # fptosi does not (registered in REJECTS.md).
                lhs = self.float_emit(
                    pre, f"fptosi {self.float_core(lhs)}", None)
            else:
                raise Rt2Sa3Error("CastUnsupported", t[2], name)
        if name in CAST_IDENTITY:
            return f"({lhs})"
        if name == "bool":
            return f"(({lhs}) != 0)"
        if name in CAST_MASK:
            return f"(({lhs}) & {CAST_MASK[name]})"
        if name in CAST_SIGN:
            mask, sign = CAST_SIGN[name]
            # sign extension without shifts: SA shr arithmetic-vs-
            # logical is not established here, do not guess it.
            return f"(((({lhs}) & {mask}) ^ {sign}) - {sign})"
        raise Rt2Sa3Error("CastUnsupported", t[2], name)

    def unary(self, pre):
        t = self.peek()
        if t[0] in ("-", "!"):
            self.next()
            # batch7 merge fix (demos 85_operators silent-wrong
            # since batch6): Rust `!` is bitwise-not on integers
            # (!1 == -2) and logical-not on bools. One-word scalar
            # model tracks no bool type, so an integer-literal
            # operand (optionally parenthesised / negated) is
            # bitwise; every other operand keeps logical-not.
            # `!int_var` therefore still reads logical -- a
            # registered limitation in REJECTS.md, not silent
            # for the literal shape demos/bob actually use.
            int_lit = False
            if t[0] == "!":
                j = self.i
                while self.toks[j][0] == "(":
                    j += 1
                if self.toks[j][0] == "-":
                    j += 1
                int_lit = self.toks[j][0] == "INT"
            v = self.unary(pre)
            if self.is_string_text(v):
                raise Rt2Sa3Error("StringOpUnsupported", t[2], t[0])
            self.reject_agg_scalar(v, t[2], t[0])
            if self.float_of(v) is not None:
                if t[0] == "!":
                    raise Rt2Sa3Error("FloatOpUnsupported", t[2],
                                      "! on a float")
                return self.float_emit(
                    pre, f"fneg {self.float_core(v)}",
                    self.float_of(v))
            if t[0] == "-":
                return f"(0 - {v})"
            if int_lit:
                return f"(0 - ({v}) - 1)"
            return f"({v} == 0)"
        if t[0] == "&" and self._str_ahead_at(self.i + 1):
            # &s / &"x" / &String::from(..): flat copy, & erased.
            self.next()
            return self.atom(pre)
        if t[0] == "&" and self.slice_value_ahead():
            # &v / &[..] / &v[lo..hi] in expression position:
            # snapshot slice temp; atom postfix (.len/.iter/[i])
            # reads it, scalar use rejects as a slice value.
            return self.atom(pre)  # atom eats the slice form
        if t[0] == "&&":
            raise Rt2Sa3Error("BorrowNestedUnsupported", t[2],
                              "&&T double reference")
        if t[0] == "&":
            # borrow in a general expression position escapes:
            # let / call-arg / ref-assign positions intercept
            # before expr() and never reach here
            raise Rt2Sa3Error(
                "BorrowEscapeUnsupported", t[2],
                "borrow only as let binding, call argument, "
                "or reference assignment")
        if t[0] == "*":
            self.next()
            nt = self.peek()
            if nt[0] == "(" and self.peek(1)[0] == "ID" and \
                    self.peek(2)[0] == ")":
                self.next()
                nt = self.next()
                self.expect(")")
            elif nt[0] == "ID":
                nt = self.next()
            else:
                raise Rt2Sa3Error(
                    "DerefUnsupported", t[2],
                    "deref only of a reference binding")
            marker, info = self.lookup_ref(nt[1])
            if marker is None:
                raise Rt2Sa3Error(
                    "DerefUnsupported", t[2],
                    f"*{nt[1]} is not a reference")
            self.ref_usable(nt[1], marker, info, nt[2])
            if info["kind"] in ("refstruct", "refmutstruct"):
                if self.peek()[0] in (".", ")"):
                    return marker
                raise Rt2Sa3Error(
                    "BorrowValueUnsupported", t[2],
                    f"*{nt[1]} struct value; use "
                    f"{nt[1]}.field or let q = *{nt[1]}")
            return self.scalar_read(pre, info["target"])
        if t[0] in ("|", "||"):
            raise Rt2Sa3Error("ClosureUnsupported", t[2],
                              "closure only as let binding or "
                              "closure-param argument")
        return self.atom(pre)

    def atom(self, pre):
        """Primary plus postfix: struct field read (hoisted temp,
        sa3 takes field read only as whole RHS), tuple index,
        array index (const direct, variable if-chain select),
        array .len(), impl method call, and batch5 `?` on an
        Option/Result operand (payload var, constructor, or
        Option/Result-returning call, optionally parenthesised).
        A payload base text never escapes atom() into a scalar
        context: without a following `?` or `.method` it rejects
        here, except inside `(operand)?` (outer atom consumes
        the postfix) or an aggregate context (agg_expr_depth,
        fam-ret let/return/arg value positions)."""
        if self.peek()[0] == "&" and self.slice_value_ahead():
            # &v / &[..] / &v[lo..hi]: snapshot slice temp,
            # postfix (.len/.iter/[i]) below reads it; a bare
            # slice in scalar position rejects downstream.
            slots = self.slice_value_slots(
                pre, self.peek()[2], "slice")
            text = self.materialize_agg(pre, ("slice", "i64"),
                                         slots)
        elif self._some_vec_ahead():
            _kind, slots = self.nested_value_slots(
                pre, ("optvec", "i64"), self.peek()[2], "atom")
            text = self.materialize_agg(
                pre, ("optvec", "i64"), slots)
        elif self.ctor_ahead() is not None:
            ename, slots = self.parse_payload_ctor(pre)
            text = self.bind_payload_slots(pre, ename, slots)
        elif self.payload_call_ahead() is not None:
            ename, slots = self.parse_payload_call(pre)
            text = self.bind_payload_slots(pre, ename, slots)
        elif self.peek()[0] == "(" and \
                self.toks[self._match_bracket(self.i) + 1][0] \
                in ("?", "."):
            self.next()
            self.paren_operand += 1
            try:
                text = self.expr(pre)
            finally:
                self.paren_operand -= 1
            self.expect(")")
            text = f"({text})"
        else:
            text = self.primary(pre)
        seen_field = False
        while True:
            if self.peek()[0] == "?":
                qt = self.next()
                core = text.strip().strip("()")
                if core in self.nested:
                    raise Rt2Sa3Error(
                        "TryUnsupported", qt[2],
                        "`?` on a nested container value "
                        "(Option<Vec<..>> propagation not "
                        "eaten; use is_some/unwrap)")
                if core in self.payloads:
                    ename, n = self.payloads[core]
                    text = self.try_lower(
                        pre, ename,
                        [f"{core}_{i}" for i in range(n)], qt[2])
                    seen_field = True
                    continue
                if self.cur_ret is not None:
                    raise Rt2Sa3Error(
                        "TryTypeMismatch", qt[2],
                        f"`?` on a scalar value inside a fn "
                        f"returning {self.cur_ret}")
                raise Rt2Sa3Error(
                    "TryUnsupported", qt[2],
                    "`?` only on Option/Result inside a fn "
                    "returning Option/Result")
            if self.peek()[0] == "[":
                core0 = text.strip().strip("()")
                if core0 in self.dynvecs:
                    text = self.dynvec_call(
                        pre, core0, self.peek()[2])
                    seen_field = True
                    continue
                br = self.next()
                core = text.strip().strip("()")
                base, kind, n = self.lookup_agg(core) \
                    if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", core) \
                    else (None, None, None)
                # lookup_agg keys on source name; core may be base
                if base is None and core in self.arrays:
                    base, kind, n = core, "array", self.arrays[core]
                if core in self.conts:
                    base, kind = core, self.conts[core]
                elif core in self.vecs:
                    base, kind = core, "vec"
                if core in self.nested:
                    base, kind = core, self.nested[core]
                if kind not in ("array", "vec", "hashmap",
                                "btreemap", "btreestr",
                                "vecdeque", "vecvec", "vecopt"):
                    raise Rt2Sa3Error(
                        "IndexUnsupported", br[2],
                        "string index unsupported; use bytes()"
                        if core in self.strings else
                        "HashSet is not indexable; use contains()"
                        if kind == "hashset" else
                        "Duration is not indexable"
                        if kind == "duration" else
                        "Path is not indexable"
                        if kind in ("path", "pathbuf") else
                        "Option<Vec<..>> is not indexable; "
                        "unwrap() first"
                        if kind == "optvec" else
                        "index only on a fixed array, Vec, "
                        "map, VecDeque or nested Vec var")
                if kind == "btreestr":
                    idx_pre = []
                    keybase = self.parse_string_expr(
                        idx_pre, "str", br[2], "BTreeMap index")
                    self.expect("]")
                    pre += idx_pre
                    text = self._btstr_index_select(
                        pre, base, keybase, br[2])
                    seen_field = True
                    continue
                idx_pre = []
                idx = self.expr(idx_pre)
                self.reject_agg_scalar(idx, br[2], "index")
                self.check_scalar_text(idx, br[2])
                self.expect("]")
                pre += idx_pre
                if kind in ("vecvec", "vecopt"):
                    text = self.nested_index_temp(
                        pre, base, kind, idx, br[2])
                elif kind in ("hashmap", "btreemap"):
                    text = self.cont_index_select(pre, base, idx,
                                                  br[2])
                elif kind in ("vec", "vecdeque"):
                    if re.fullmatch(r"\d+", idx.strip()):
                        i = int(idx.strip())
                        if i >= VEC_CAP:
                            raise Rt2Sa3Error(
                                "VecIndexOutOfBounds", br[2],
                                f"{i} >= cap {VEC_CAP}")
                        self.trap_if(pre, f"{i} >= {base}_0")
                        text = f"({base}_{i + 1} + 0)"
                    else:
                        text = self.vec_select(pre, base, idx,
                                               br[2])
                elif re.fullmatch(r"\d+", idx.strip()):
                    i = int(idx.strip())
                    if i >= n:
                        raise Rt2Sa3Error("ArrayIndexOutOfBounds",
                                          br[2], f"{i} >= {n}")
                    text = f"({base}_{i} + 0)"
                else:
                    text = self.array_select(pre, base, n, idx, br[2])
                seen_field = True
                continue
            if self.peek()[0] != ".":
                break
            dot = self.next()
            if self.peek()[0] == "INT":
                it = self.next()
                core = text.strip().strip("()")
                base, kind, n = (core, "tuple", self.tuples[core]) \
                    if core in self.tuples else (None, None, None)
                if kind != "tuple":
                    # source-name form: scopes map name -> base, but
                    # primary already returned the emitted base
                    raise Rt2Sa3Error("TupleIndexUnsupported", dot[2],
                                      core)
                i = int(it[1])
                if i >= n:
                    raise Rt2Sa3Error("TupleIndexOutOfBounds", dot[2],
                                      f"{i} >= {n}")
                text = f"({base}_{i} + 0)"
                seen_field = True
                continue
            f = self.expect("ID")
            core = text.strip().strip("()")
            if self.stop_at_bytes and core in self.strings and \
                    f[1] in ("bytes", "as_bytes"):
                self.i -= 2  # leave .bytes() for for_stmt
                break
            if self.peek()[0] == "::" and self.peek(1)[0] == "<":
                raise Rt2Sa3Error("TurbofishUnsupported", f[2],
                                  f[1] + "::<...>")
            if self.peek()[0] in ("<", "<<") and \
                    self.generic_call_ahead(self.i):
                raise Rt2Sa3Error("GenericUnsupported", f[2],
                                  f[1] + "<...>")
            core = text.strip().strip("()")
            if self.peek()[0] == "(":
                # method call: array .len() or impl method
                if f[1] == "len" and core in self.arrays:
                    self.next(); self.expect(")")
                    text = str(self.arrays[core])
                    seen_field = True
                    continue
                if f[1] in ("iter", "into_iter") and \
                        core in self.nested:
                    text = self.nested_method(pre, core, f)
                    seen_field = True
                    continue
                if f[1] in ("iter", "into_iter") and \
                        (core in self.vecs or core in self.arrays):
                    text = self.iter_chain(pre, core, f)
                    seen_field = True
                    continue
                if f[1] in self.ITER_METHODS and \
                        (core in self.vecs or core in self.arrays):
                    raise Rt2Sa3Error(
                        "IteratorUnsupported", f[2],
                        f"{f[1]}() needs an .iter() chain "
                        "ending in .sum()/.count()")
                text = self.method_call(pre, core, f)
                # a struct-valued method result (derive clone,
                # agg-return method) may take one .field next;
                # scalar results keep the chain reject
                seen_field = self.ty_of(text) is None
                continue
            if core in self.strings:
                raise Rt2Sa3Error("StringFieldUnsupported", f[2],
                                  f[1])
            if core in self.conts:
                raise Rt2Sa3Error(
                    CONT_PREFIX[self.conts[core]] +
                    "FieldUnsupported", f[2], f[1])
            if core in self.dyn_bases:
                raise Rt2Sa3Error(
                    "DynFieldUnsupported", f[2],
                    f"dyn {self.dyn_bases[core]}.{f[1]}: "
                    "trait objects have no fields")
            if core in self.vecs:
                raise Rt2Sa3Error("VecFieldUnsupported", f[2],
                                  f[1])
            if core in self.nested:
                raise Rt2Sa3Error("NestedFieldUnsupported", f[2],
                                  f[1])
            if seen_field:
                raise Rt2Sa3Error("StructFieldChainUnsupported", f[2], f[1])
            if core == "__rt_self" and self.self_info is not None:
                sname, _kind, fields = self.self_info
                if f[1] not in fields:
                    raise Rt2Sa3Error("StructUnknownField", f[2],
                                      f"{sname}.{f[1]}")
                text = f"({fields[f[1]]} + 0)"
                seen_field = True
                continue
            if core in self.refs:
                info = self.refs[core]
                if info["kind"] not in ("refstruct",
                                        "refmutstruct"):
                    raise Rt2Sa3Error(
                        "StructFieldOnScalar", f[2], core)
                sname = info["sname"]
                if f[1] not in [x for x, _ in
                                self.structs[sname]]:
                    raise Rt2Sa3Error(
                        "StructUnknownField", f[2],
                        f"{sname}.{f[1]}")
                text = self.struct_field_read(
                    pre, info["target"], sname, f[1])
                seen_field = True
                continue
            m = re.fullmatch(r"\(+([A-Za-z_][A-Za-z0-9_]*)\)+", text.strip())
            recv = m.group(1) if m else text
            ty = self.ty_of(recv)
            if ty is None:
                found, _ = self.lookup_var(recv)
                raise Rt2Sa3Error(
                    "StructFieldOnScalar" if found
                    else "StructFieldReceiverUnknown", f[2], recv)
            if f[1] not in [x for x, _ in self.structs[ty]]:
                raise Rt2Sa3Error("StructUnknownField", f[2],
                                  f"{ty}.{f[1]}")
            tmp = self.fresh()
            pre.append(f"let {tmp} = {recv}.{f[1]}")
            text, seen_field = tmp, True
        if text.strip().strip("()") == "__rt_self":
            raise Rt2Sa3Error("SelfValueUnsupported", self.peek()[2],
                              "bare self value; use self.field")
        core = text.strip().strip("()")
        if core in self.refs and self.paren_operand == 0:
            raise Rt2Sa3Error(
                "BorrowEscapeUnsupported", self.peek()[2],
                "reference value escapes; dereference it or "
                "pass it as a borrow")
        if core in self.payloads and self.paren_operand == 0 \
                and self.agg_expr_depth == 0:
            raise Rt2Sa3Error(
                "PayloadValueUnsupported", self.peek()[2],
                f"{self.payloads[core][0]} value only as "
                "let/assign/arg/match scrutinee/return value, "
                "method receiver, or `?` operand")
        return text

    def string_method(self, pre, base, f):
        """s.len()/is_empty()/to_string()/to_owned()/clone()/
        push(c)/push_str(t)/clear() on a flattened string base.
        push/push_str/clear need a mut String binding (temps from
        String::from/to_string/concat are mut String)."""
        kind = self.strings[base]
        meth = f[1]
        if meth in ("len", "is_empty"):
            self.expect("("); self.expect(")")
            return f"({base}_0 + 0)" if meth == "len" \
                else f"({base}_0 == 0)"
        if meth in ("to_string", "to_owned", "clone"):
            self.expect("("); self.expect(")")
            if kind == "bytes" and meth != "clone":
                raise Rt2Sa3Error("MethodUnsupported", f[2],
                                  f"bytes.{meth}")
            return self.copy_string(
                pre, base, kind if meth == "clone" else "String")
        if meth == "starts_with":
            # byte-prefix test on the flat slots: pattern no
            # longer than the string and every pattern byte
            # equal at the same offset (stale bytes past either
            # len ignored, same shape as string_eq)
            self.expect("(")
            pat = self.parse_string_expr(pre, "str", f[2],
                                         "starts_with")
            self.expect(")")
            if (self.strings[pat] == "bytes") != (kind == "bytes"):
                raise Rt2Sa3Error(
                    "StringTypeMismatch", f[2],
                    "starts_with between byte string and str")
            terms = [f"({pat}_0 <= {base}_0)"]
            for i in range(1, STR_SLOTS):
                terms.append(
                    f"((({i - 1} < {pat}_0) == 0) | "
                    f"({base}_{i} == {pat}_{i}))")
            return "(" + " & ".join(terms) + ")"
        if meth in ("bytes", "as_bytes"):
            raise Rt2Sa3Error(
                "StringBytesUnsupported", f[2],
                f"{meth}() only as a for iterable")
        if meth in ("push", "push_str", "clear"):
            if kind != "String":
                raise Rt2Sa3Error(
                    "StringMutateUnsupported", f[2],
                    f"{meth} on {kind}; only String mutates")
            if not self.agg_mut.get(base, False):
                raise Rt2Sa3Error("ImmutableAssign", f[2],
                                  f"{meth} on immutable String")
            self.expect("(")
            if meth == "clear":
                self.expect(")")
                pre.append(f"{base}_0 = 0")
            elif meth == "push":
                e = self.expr(pre)
                self.check_scalar(e, f[2], "push")
                self.expect(")")
                self.push_char(pre, base, e, f[2])
            else:
                src = self.parse_string_expr(pre, "str", f[2],
                                             "push_str")
                self.expect(")")
                self.append_string(pre, base, src, f[2])
            return "(0 + 0)"
        raise Rt2Sa3Error("MethodUnsupported", f[2],
                          f"{kind}.{meth}")

    def method_call(self, pre, recv_core, f):
        """recv.method(args): impl method on a struct var, a
        &P/&mut P reference, or self; or Option/Result/payload
        tag methods. &mut self receiver travels as a ptr with
        writeback after the call (see receiver_borrow_slots);
        &self / value self receivers copy field slots."""
        if recv_core in self.payloads:
            return self.payload_method(pre, recv_core, f)
        if recv_core in self.strings:
            return self.string_method(pre, recv_core, f)
        if recv_core in self.nested:
            return self.nested_method(pre, recv_core, f)
        if recv_core in self.dynvecs:
            if f[1] in ("len", "is_empty", "capacity"):
                self.expect("("); self.expect(")")
                if f[1] == "len":
                    return f"({recv_core}_0 + 0)"
                if f[1] == "capacity":
                    return str(DYNVEC_CAP)
                tmp = self.fresh()
                pre.append(f"let mut {tmp} = 0")
                pre.append(f"if {recv_core}_0 == 0 {{")
                pre.append(f" {tmp} = 1")
                pre.append("}")
                return f"({tmp} + 0)"
            raise Rt2Sa3Error(
                "DynVecMethodUnsupported", f[2],
                f"Vec<dyn Fn>.{f[1]} (push/clear/pop "
                "statement, v[i](args), len/is_empty/"
                "capacity only)")
        if recv_core in self.conts:
            return self.cont_method(pre, recv_core,
                                    self.conts[recv_core], f)
        if recv_core in self.vecs:
            return self.vec_method(pre, recv_core, f)
        if recv_core in self.arrays:
            if f[1] == "as_slice":
                self.expect("("); self.expect(")")
                n = self.arrays[recv_core]
                if n > VEC_CAP:
                    raise Rt2Sa3Error(
                        "SliceCapExceeded", f[2],
                        f"array of {n} past slice cap {VEC_CAP}")
                slots = [str(n)] + \
                    [f"{recv_core}_{i}" for i in range(n)] + \
                    ["0"] * (VEC_CAP - n)
                return self.materialize_agg(
                    pre, ("slice", "i64"), slots)
            if f[1] == "is_empty":
                self.expect("("); self.expect(")")
                return "1" if self.arrays[recv_core] == 0 else "0"
            raise Rt2Sa3Error("MethodUnsupported", f[2],
                              f"array.{f[1]}")
        is_self = recv_core == "__rt_self" and \
            self.self_info is not None
        recv_ref = self.refs.get(recv_core)
        if is_self:
            ty = self.self_info[0]
        elif recv_ref is not None and recv_ref["kind"] in (
                "refstruct", "refmutstruct"):
            ty = recv_ref["sname"]
        else:
            ty = self.ty_of(recv_core)
        if recv_core in self.dyn_bases:
            # dyn receiver: dispatch the trait method of the
            # concrete struct, never an inherent same-name
            # method; non-trait methods are loud
            trait = self.dyn_bases[recv_core]
            impl = self.trait_impls.get((trait, ty))
            if impl is None or f[1] not in impl["methods"]:
                raise Rt2Sa3Error(
                    "DynMethodUnsupported", f[2],
                    f"dyn {trait}.{f[1]} is not a trait "
                    "method")
            info = impl["methods"][f[1]]
            if info["self_kind"] == "refmut" and \
                    not self.struct_mut.get(recv_core, False):
                raise Rt2Sa3Error(
                    "BorrowMutateUnsupported", f[2],
                    f"dyn {trait}.{f[1]} needs &mut self; "
                    "receiver is a shared dyn binding")
            # fall through with info preset below
            return self._method_call_info(
                pre, recv_core, f, ty, info, is_self,
                recv_ref)
        if f[1] == "clone" and ty is not None and \
                (ty, "clone") not in self.methods and \
                "Clone" in self.derives.get(ty, ()):
            # derive(Clone): field-wise copy into a fresh struct
            # temp (fields are i64-class in this subset, so the
            # copy is exact; a user impl clone takes precedence
            # above via self.methods)
            self.expect("("); self.expect(")")
            if is_self:
                target = ("self",)
            elif recv_ref is not None and recv_ref["kind"] in (
                    "refstruct", "refmutstruct"):
                target = recv_ref["target"]
            else:
                target = ("struct", recv_core)
            slots = self.struct_fields_read(pre, target, ty)
            return self.materialize_agg(pre, ("struct", ty), slots)
        if f[1] in ("kind", "raw_os_error") and \
                recv_core in self.io_errors and not is_self \
                and recv_ref is None:
            # batch8 fam-fs: io::Error is a kind-code word,
            # kind() is the identity read; there is no OS
            # errno behind it, so raw_os_error stays loud
            # instead of faking None/Some.
            if f[1] == "raw_os_error":
                raise Rt2Sa3Error(
                    "IoUnsupported", f[2],
                    "Error::raw_os_error: no OS errno "
                    "modelled (kind-only Error)")
            self.expect("("); self.expect(")")
            return f"({recv_core} + 0)"
        if ty is None and f[1] in ("clone", "into", "try_into") and \
                not is_self and recv_ref is None:
            # scalar clone/into: identity on the one-word scalar
            # representation (same caliber as identity cast);
            # try_into yields Result Ok(value) -- target width is
            # not modelled, no truncation (documented batch7)
            if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", recv_core) and \
                    not self.lookup_var(recv_core)[0] and \
                    recv_core not in self.temp_ty:
                raise Rt2Sa3Error("MethodUnsupported", f[2], f[1])
            self.expect("("); self.expect(")")
            if f[1] in ("clone", "into"):
                return f"({recv_core} + 0)"
            if "Result" not in self.builtins:
                raise Rt2Sa3Error(
                    "MethodUnsupported", f[2],
                    "try_into: Result builtin shadowed")
            return self.bind_payload_slots(
                pre, "Result",
                [str(self.variant_info("Result", "Ok")[0]),
                 f"({recv_core}) + 0"])
        if ty is None and not is_self and recv_ref is None and \
                f[1] in ("cmp", "is_lt", "is_eq", "is_gt",
                         "is_le", "is_ge", "then", "min", "max",
                         "clamp", "abs", "signum", "is_positive",
                         "is_negative", "is_zero"):
            # scalar Ordering surface (batch8): cmp -> sign
            # -1/0/1 (Ordering::Less/Equal/Greater values),
            # is_* on an Ordering value, then, and the plain
            # integer min/max/clamp/abs/signum helpers
            if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*",
                            recv_core) and \
                    not self.lookup_var(recv_core)[0] and \
                    recv_core not in self.temp_ty:
                raise Rt2Sa3Error("MethodUnsupported", f[2], f[1])
            if recv_core in self.float_texts:
                raise Rt2Sa3Error(
                    "MethodUnsupported", f[2],
                    f"float.{f[1]} not modelled")
            if f[1] in ("is_lt", "is_eq", "is_gt", "is_le",
                        "is_ge", "is_positive", "is_negative",
                        "is_zero", "abs", "signum"):
                self.expect("("); self.expect(")")
                if f[1] == "abs":
                    self.trap_if(
                        pre,
                        f"{recv_core} == "
                        "(0 - 9223372036854775807 - 1)")
                    res = self.fresh()
                    pre.append(f"let mut {res} = {recv_core} + 0")
                    pre.append(f"if {res} < 0 {{")
                    pre.append(f" {res} = 0 - {res}")
                    pre.append("}")
                    return f"({res} + 0)"
                if f[1] == "signum":
                    res = self.fresh()
                    pre.append(f"let mut {res} = 0")
                    pre.append(f"if {recv_core} < 0 {{")
                    pre.append(f" {res} = 0 - 1")
                    pre.append("}")
                    pre.append(f"if {recv_core} > 0 {{")
                    pre.append(f" {res} = 1")
                    pre.append("}")
                    return f"({res} + 0)"
                op = {"is_lt": "< 0", "is_eq": "== 0",
                      "is_gt": "> 0", "is_le": "<= 0",
                      "is_ge": ">= 0", "is_positive": "> 0",
                      "is_negative": "< 0",
                      "is_zero": "== 0"}[f[1]]
                return f"({recv_core} {op})"
            self.expect("(")
            if f[1] == "cmp":
                self.accept("&")
            e = self.expr(pre)
            self.check_scalar_text(e, f[2])
            lo = hi = None
            if f[1] == "clamp":
                self.expect(",")
                lo = self.fresh()
                pre.append(f"let {lo} = ({e}) + 0")
                e2 = self.expr(pre)
                self.check_scalar_text(e2, f[2])
                hi = self.fresh()
                pre.append(f"let {hi} = ({e2}) + 0")
            self.accept(",")
            self.expect(")")
            other = self.fresh()
            if f[1] != "clamp":
                pre.append(f"let {other} = ({e}) + 0")
            res = self.fresh()
            pre.append(f"let mut {res} = {recv_core} + 0")
            if f[1] == "cmp":
                pre.append(f"{res} = 0")
                pre.append(f"if {recv_core} < {other} {{")
                pre.append(f" {res} = 0 - 1")
                pre.append("}")
                pre.append(f"if {recv_core} > {other} {{")
                pre.append(f" {res} = 1")
                pre.append("}")
            elif f[1] == "then":
                pre.append(f"if {res} == 0 {{")
                pre.append(f" {res} = {other} + 0")
                pre.append("}")
            elif f[1] == "min":
                pre.append(f"if {other} < {res} {{")
                pre.append(f" {res} = {other} + 0")
                pre.append("}")
            elif f[1] == "max":
                pre.append(f"if {other} > {res} {{")
                pre.append(f" {res} = {other} + 0")
                pre.append("}")
            else:  # clamp
                self.trap_if(pre, f"{lo} > {hi}")
                pre.append(f"if {res} < {lo} {{")
                pre.append(f" {res} = {lo} + 0")
                pre.append("}")
                pre.append(f"if {res} > {hi} {{")
                pre.append(f" {res} = {hi} + 0")
                pre.append("}")
            return f"({res} + 0)"
        if ty is None or (ty, f[1]) not in self.methods:
            raise Rt2Sa3Error("MethodUnsupported", f[2], f[1])
        info = self.methods[(ty, f[1])]
        return self._method_call_info(
            pre, recv_core, f, ty, info, is_self, recv_ref)

    def _method_call_info(self, pre, recv_core, f, ty, info,
                          is_self, recv_ref):
        """Method call with resolved info (inherent/trait/dyn
        receiver): receiver slots, args, spec specialisation,
        fam-ret result."""
        if info.get("ambiguous"):
            raise Rt2Sa3Error(
                "TraitMethodAmbiguous", f[2],
                f"{ty}.{f[1]} from traits "
                + ", ".join(info["ambiguous"])
                + "; call Trait::" + f[1] + "(recv, ...)")
        if info.get("ret") == ("vec", "i64"):
            raise Rt2Sa3Error("VecReturnUnsupported", f[2],
                              f"{ty}::{f[1]} impl Vec return")
        if info.get("ret") is not None and \
                info["ret"][0] in NESTED_KINDS:
            raise Rt2Sa3Error(
                "NestedReturnUnsupported", f[2],
                f"{ty}::{f[1]} impl nested-container return")
        if info.get("ret") is not None and \
                info["ret"][0] in CONT_PREFIX:
            raise Rt2Sa3Error(
                CONT_PREFIX[info["ret"][0]] + "ReturnUnsupported",
                f[2],
                f"{ty}::{f[1]} impl "
                f"{CONT_PREFIX[info['ret'][0]]} return")
        if info["self_kind"] is None:
            raise Rt2Sa3Error("MethodUnsupported", f[2],
                              f[1] + " is an associated fn; call "
                              f"{ty}::{f[1]}(...)")
        frame = self._new_call_frame()
        wb = []
        if info["self_kind"] == "refmut":
            if is_self:
                if self.self_info[1] == "ref":
                    raise Rt2Sa3Error(
                        "BorrowMutateUnsupported", f[2],
                        f"{ty}::{f[1]} needs &mut self, "
                        "receiver is &self")
                place = {"form": "struct", "sname": ty,
                         "root": ("self",),
                         "target": ("self",),
                         "mut_ok": True,
                         "through": "__rt_self_borrow",
                         "syntax_mut": True, "forward": False,
                         "temp": False}
            elif recv_ref is not None:
                if recv_ref["kind"] == "refstruct":
                    raise Rt2Sa3Error(
                        "BorrowMutateUnsupported", f[2],
                        f"{ty}::{f[1]} needs &mut self, "
                        "receiver is a shared reference")
                place = self._place_from_info(
                    recv_core, recv_ref, True)
            else:
                if recv_core in self.temp_ty:
                    raise Rt2Sa3Error(
                        "BorrowMutTemporaryUnsupported", f[2],
                        f"{ty}::{f[1]} &mut self on a "
                        "temporary receiver")
                place = {"form": "struct", "sname": ty,
                         "root": self.base_root.get(
                             recv_core, ("base", recv_core)),
                         "target": ("struct", recv_core),
                         "mut_ok": bool(self.struct_mut.get(
                             recv_core, False)),
                         "through": None, "syntax_mut": True,
                         "forward": False, "temp": False}
            hoisted, wb = self.receiver_borrow_slots(
                pre, place, f[2], f"{ty}::{f[1]}", frame)
        else:
            if recv_ref is not None and \
                    info["self_kind"] == "value":
                raise Rt2Sa3Error(
                    "BorrowValueUnsupported", f[2],
                    f"{ty}::{f[1]} takes self by value; "
                    "cannot move out of a borrow")
            if is_self and info["self_kind"] == "value" and \
                    self.self_info[1] == "ref":
                raise Rt2Sa3Error(
                    "BorrowValueUnsupported", f[2],
                    f"{ty}::{f[1]} takes self by value; "
                    "receiver is &self")
            if is_self:
                place = {"root": ("self",),
                         "through": "__rt_self_borrow"}
                target = ("self",)
            elif recv_ref is not None:
                place = {"root": recv_ref["root"],
                         "through": recv_core}
                target = recv_ref["target"]
            else:
                place = {"root": self.base_root.get(
                             recv_core, ("base", recv_core)),
                         "through": None}
                target = ("struct", recv_core)
            self._frame_borrow_check(
                frame, place,
                info["self_kind"] == "value", f[2],
                f"{ty}::{f[1]}")
            hoisted = self.hoist_args(
                pre, self.struct_fields_read(pre, target, ty))
        sig = info.get("sig") or [("scalar",)] * info["arity"]
        args, closures, arg_wb = self.call_args(
            pre, sig, f[2], f"{ty}::{f[1]}", frame)
        mangled = info["mangled"]
        if closures:
            if info.get("origin") != "inherent" or \
                    "index" not in info:
                raise Rt2Sa3Error(
                    "DynParamUnsupported", f[2],
                    "dyn/closure param of trait method")
            mangled, slots = self._spec_call(
                ("method", ty, f[1]), f"{ty}_{f[1]}",
                info["index"], sig, closures, ty, f[2],
                f"{ty}::{f[1]}")
            args += slots
        hoisted += args
        # fam-ret: aggregate return materialises a temp base
        # (payload base for Option/Result), so `?` / method
        # postfix in atom() read its slots; atom() rejects the
        # base if neither follows.
        return self.call_result_text(
            pre, mangled, hoisted, info.get("ret"),
            wb + arg_wb, float_width=info.get("float_ret"))

    def vec_method(self, pre, base, f):
        """Scalar-valued Vec methods in expression position.
        push/clear are unit: statement position only (stmt
        intercepts), here they reject loudly instead of faking a
        value. pop yields an Option payload temp, so a following
        .unwrap()/.is_some() chains through payload_method and
        any scalar use rejects as a payload value."""
        meth = f[1]
        if base in self.nested_snap and meth in (
                "push", "pop", "clear"):
            raise Rt2Sa3Error(
                "NestedSnapshotMutateUnsupported", f[2],
                f"{meth} on a v[i] snapshot copy would not "
                "write back; use v[i].push(..) statement form")
        if base in self.slices and meth in ("push", "pop",
                                            "clear"):
            raise Rt2Sa3Error(
                "SliceMutateUnsupported", f[2],
                f"{meth} on a &[i64] slice (read-only snapshot)")
        if meth == "as_slice":
            if base in self.slices:
                raise Rt2Sa3Error(
                    "SliceMethodUnsupported", f[2],
                    "as_slice on a &[i64] slice")
            self.expect("("); self.expect(")")
            return self.materialize_agg(
                pre, ("slice", "i64"),
                [f"{base}_{i}" for i in range(VEC_SLOTS)])
        if meth in ("len", "is_empty", "capacity"):
            if meth == "capacity" and base in self.slices:
                raise Rt2Sa3Error(
                    "SliceMethodUnsupported", f[2],
                    "capacity on a &[i64] slice")
            self.expect("("); self.expect(")")
            if meth == "len":
                return f"({base}_0 + 0)"
            if meth == "is_empty":
                return f"({base}_0 == 0)"
            return str(VEC_CAP)
        if meth == "contains":
            self.expect("(")
            self.accept("&")  # contains(&x) and contains(x)
            e = self.expr(pre)
            self.check_scalar_text(e, f[2])
            self.expect(")")
            xv, res = self.fresh(), self.fresh()
            pre.append(f"let {xv} = ({e}) + 0")
            pre.append(f"let mut {res} = 0")
            for i in range(VEC_CAP):
                pre.append(f"if {i} < {base}_0 {{")
                pre.append(f" if {base}_{i + 1} == {xv} {{")
                pre.append(f"  {res} = 1")
                pre.append(" }")
                pre.append("}")
            return f"({res} + 0)"
        if meth == "pop":
            # rewind to the receiver name is impossible here (atom
            # already consumed it); rebuild slots from base
            self.check_vec_mut(base, f[2], "pop")
            self.expect("("); self.expect(")")
            if "Option" not in self.builtins:
                raise Rt2Sa3Error("VecMethodUnsupported", f[2],
                                  "pop: Option builtin shadowed")
            tag, val = self.fresh(), self.fresh()
            pre.append(f"let mut {tag} = 0")
            pre.append(f"let mut {val} = 0")
            pre.append(f"if {base}_0 > 0 {{")
            pre.append(f" {tag} = 1")
            for i in range(VEC_CAP):
                pre.append(f" if {base}_0 == {i + 1} {{")
                pre.append(f"  {val} = {base}_{i + 1} + 0")
                pre.append(" }")
            pre.append(f" {base}_0 = {base}_0 - 1")
            pre.append("}")
            pbase = self.fresh().replace("__rt_t", "__rt_u")
            self.payloads[pbase] = ("Option", 2)
            self.agg_mut[pbase] = True
            pre.append(f"let mut {pbase}_0 = {tag} + 0")
            pre.append(f"let mut {pbase}_1 = {val} + 0")
            return pbase
        if meth in ("try_reserve", "try_reserve_exact"):
            # fixed cap16 model: reserving within cap is Ok(0);
            # past cap is Err(1) (capacity failure is part of
            # this API's contract -- the caller sees it, nothing
            # is silently allocated or dropped). Negative count
            # is Err too. No mutation either way.
            if base in self.slices:
                raise Rt2Sa3Error(
                    "SliceMethodUnsupported", f[2],
                    f"&[i64].{meth}")
            self.check_vec_mut(base, f[2], meth)
            if "Result" not in self.builtins:
                raise Rt2Sa3Error(
                    "VecMethodUnsupported", f[2],
                    f"{meth}: Result builtin shadowed")
            self.expect("(")
            e = self.expr(pre)
            self.check_scalar_text(e, f[2])
            self.expect(")")
            nv, tag, val = self.fresh(), self.fresh(), self.fresh()
            pre.append(f"let {nv} = ({e}) + 0")
            ok_tag = self.variant_info("Result", "Ok")[0]
            err_tag = self.variant_info("Result", "Err")[0]
            pre.append(f"let mut {tag} = {err_tag}")
            pre.append(f"let mut {val} = 1")
            pre.append(f"if {nv} >= 0 {{")
            pre.append(f" if {nv} <= {VEC_CAP} - {base}_0 {{")
            pre.append(f"  {tag} = {ok_tag}")
            pre.append(f"  {val} = 0")
            pre.append(" }")
            pre.append("}")
            return self.bind_payload_slots(pre, "Result",
                                           [tag, val])
        if meth in ("push", "clear"):
            raise Rt2Sa3Error("VecMethodUnsupported", f[2],
                              f"{meth} is a statement, not a value")
        if base in self.slices:
            raise Rt2Sa3Error("SliceMethodUnsupported", f[2],
                              f"&[i64].{meth}")
        raise Rt2Sa3Error("MethodUnsupported", f[2], f"Vec.{meth}")

    def payload_method(self, pre, base, f):
        """o.is_some()/is_none()/is_ok()/is_err()/unwrap()/
        unwrap_or(d) on a flattened payload binding. unwrap on
        the wrong tag traps (div-by-zero), never a silent 0."""
        ename, _n = self.payloads[base]
        meth = f[1]
        tag_of = {}
        for var in self.payload_variants(ename):
            tag_of[var] = self.variant_info(ename, var)[0]
        if meth in ("is_some", "is_none", "is_ok", "is_err"):
            want = {"is_some": "Some", "is_none": "None",
                    "is_ok": "Ok", "is_err": "Err"}[meth]
            if want not in tag_of:
                raise Rt2Sa3Error("MethodUnsupported", f[2],
                                  f"{ename}.{meth}")
            self.expect("("); self.expect(")")
            return f"({base}_0 == {tag_of[want]})"
        if meth in ("unwrap", "unwrap_or"):
            want = "Some" if ename == "Option" else \
                "Ok" if ename in ("Result", "IoResult") else None
            if want is None:
                raise Rt2Sa3Error("MethodUnsupported", f[2],
                                  f"{ename}.{meth}")
            self.expect("(")
            if meth == "unwrap":
                self.expect(")")
                trap = self.fresh()
                pre.append(f"if {base}_0 != {tag_of[want]} {{")
                pre.append(f" let {trap} = 1 / 0")
                pre.append("}")
                return f"({base}_1 + 0)"
            d = self.expr(pre)
            self.reject_agg_scalar(d, f[2], "unwrap_or")
            self.expect(")")
            res = self.fresh()
            pre.append(f"let mut {res} = {base}_1 + 0")
            pre.append(f"if {base}_0 != {tag_of[want]} {{")
            pre.append(f" {res} = ({d}) + 0")
            pre.append("}")
            return f"({res} + 0)"
        if meth in ("copied", "cloned") and ename == "Option":
            # payload is one scalar word: copied/cloned is the
            # identity copy into a fresh Option temp
            self.expect("("); self.expect(")")
            return self.bind_payload_slots(
                pre, ename, [f"{base}_0", f"{base}_1"])
        if meth == "map" and ename in ("Option", "Result",
                                       "IoResult"):
            # o.map(|x| ..): closure runs only on Some/Ok; the
            # other tag passes through with its payload slot
            # (None's slot is zeroed by construction, Err(e)
            # keeps e). Closure captures snapshot at definition,
            # same as iter-chain map.
            good = "Some" if ename == "Option" else "Ok"
            self.expect("(")
            info = self.closure_arg(f[2], f"{ename}.map", pre)
            if len(info["sig"]) != 1 or \
                    info["sig"][0][0] != "scalar" or \
                    info.get("ret") is not None:
                raise Rt2Sa3Error(
                    "MethodUnsupported", f[2],
                    f"{ename}.map closure must take one scalar "
                    "and return a scalar")
            self.expect(")")
            tag, val = self.fresh(), self.fresh()
            pre.append(f"let mut {tag} = {base}_0 + 0")
            pre.append(f"let mut {val} = {base}_1 + 0")
            stage = []
            caps = self.hoist_args(
                stage, self.closure_capture_args(info, f[2]))
            tmp = self.fresh()
            stage.append(
                f"let {tmp} = call @{info['mangled']}"
                f"({', '.join(caps + [val])})")
            stage.append(f"{val} = {tmp} + 0")
            pre.append(f"if {tag} == {tag_of[good]} {{")
            pre += [" " + l for l in stage]
            pre.append("}")
            return self.bind_payload_slots(pre, ename, [tag, val])
        if meth == "and_then" and ename in ("Option", "Result",
                                            "IoResult"):
            # batch8 fam-fs: o.and_then(|v| Ok(..)) -- closure
            # runs only on Some/Ok and returns the same family;
            # the other tag passes through untouched. An
            # unannotated closure body is read in the receiver
            # family (73_io_result_chain shape); an annotated
            # closure must name the same family. Captures
            # snapshot at definition, same as .map.
            good = "Some" if ename == "Option" else "Ok"
            self.expect("(")
            info = self.closure_arg(
                f[2], f"{ename}.and_then", pre,
                expect_ret=("payload", ename))
            if len(info["sig"]) != 1 or \
                    info["sig"][0][0] != "scalar" or \
                    info.get("ret") != ("payload", ename):
                raise Rt2Sa3Error(
                    "MethodUnsupported", f[2],
                    f"{ename}.and_then closure must take one "
                    f"scalar and return {ename}")
            self.expect(")")
            tag, val = self.fresh(), self.fresh()
            pre.append(f"let mut {tag} = {base}_0 + 0")
            pre.append(f"let mut {val} = {base}_1 + 0")
            stage = []
            caps = self.hoist_args(
                stage, self.closure_capture_args(info, f[2]))
            slots = self.emit_call(
                stage, info["mangled"], caps + [val],
                ("payload", ename))
            stage.append(f"{tag} = {slots[0]} + 0")
            stage.append(f"{val} = {slots[1]} + 0")
            pre.append(f"if {tag} == {tag_of[good]} {{")
            pre += [" " + l for l in stage]
            pre.append("}")
            return self.bind_payload_slots(pre, ename, [tag, val])
        if meth == "map_err" and ename in ("Result", "IoResult"):
            # batch8 fam-fs: r.map_err(|e| ..) -- closure runs
            # only on Err; Ok passes through. On an io::Result
            # the closure param is a tracked io::Error (e.kind()
            # legal) and the result is a plain Result (the err
            # type changed, exactly as in Rust).
            self.expect("(")
            info = self.closure_arg(
                f[2], f"{ename}.map_err", pre,
                io_error_param=(ename == "IoResult"))
            if len(info["sig"]) != 1 or \
                    info["sig"][0][0] != "scalar" or \
                    info.get("ret") is not None:
                raise Rt2Sa3Error(
                    "MethodUnsupported", f[2],
                    f"{ename}.map_err closure must take one "
                    "scalar and return a scalar")
            self.expect(")")
            tag, val = self.fresh(), self.fresh()
            pre.append(f"let mut {tag} = {base}_0 + 0")
            pre.append(f"let mut {val} = {base}_1 + 0")
            stage = []
            caps = self.hoist_args(
                stage, self.closure_capture_args(info, f[2]))
            tmp = self.fresh()
            stage.append(
                f"let {tmp} = call @{info['mangled']}"
                f"({', '.join(caps + [val])})")
            stage.append(f"{val} = {tmp} + 0")
            pre.append(f"if {tag} == {tag_of['Err']} {{")
            pre += [" " + l for l in stage]
            pre.append("}")
            return self.bind_payload_slots(pre, "Result",
                                           [tag, val])
        raise Rt2Sa3Error("MethodUnsupported", f[2],
                          f"{ename}.{meth}")

    def generic_call(self, pre, name_tok, turbofish,
                     want_payload=False):
        """Call a generic scalar fn: one monomorphised instance
        (all scalar types share the i64 word, so instantiations
        are representation-identical; the instance body is parsed
        and emitted once at program end). Turbofish type args are
        validated as scalar/alias/type-param, then erased."""
        name = name_tok[1]
        info = self.generic_fns[name]
        if info.get("ret") == ("vec", "i64"):
            raise Rt2Sa3Error("VecReturnUnsupported", name_tok[2],
                              f"{name} generic Vec return")
        if info.get("ret") is not None and \
                info["ret"][0] in NESTED_KINDS:
            raise Rt2Sa3Error(
                "NestedReturnUnsupported", name_tok[2],
                f"{name} generic nested-container return")
        if info.get("ret") is not None and \
                info["ret"][0] in CONT_PREFIX:
            raise Rt2Sa3Error(
                CONT_PREFIX[info["ret"][0]] + "ReturnUnsupported",
                name_tok[2],
                f"{name} generic "
                f"{CONT_PREFIX[info['ret'][0]]} return")
        if turbofish:
            self.expect("::")
            self.expect("<")
            n = 0
            while True:
                k = self.ty()[0]
                if k not in ("scalar", "enum"):
                    raise Rt2Sa3Error("GenericArgUnsupported",
                                      name_tok[2], k)
                n += 1
                if not self.accept(","): break
            self.expect(">")
            if n != len(info["params"]):
                raise Rt2Sa3Error("GenericArity", name_tok[2],
                                  f"{name} wants "
                                  f"{len(info['params'])} type args")
        sig = info.get("sig") or [("scalar",)] * info["arity"]
        hoisted, closures, wb = self.call_args(
            pre, sig, name_tok[2], name)
        if closures:
            raise Rt2Sa3Error("DynParamUnsupported",
                              name_tok[2],
                              "dyn/closure param of generic fn")
        if want_payload:
            ename = info["ret"][1]
            return ename, self.payload_call_lines(
                pre, info["mangled"], ename, hoisted, wb)
        return self.call_result_text(
            pre, info["mangled"], hoisted, info.get("ret"), wb,
            float_width=info.get("float_ret"))

    def assoc_call(self, pre, name_tok, want_payload=False):
        """Struct::assoc(args) / Struct::method(recv, args) /
        Self::assoc(args) inside an impl or trait default."""
        sname = name_tok[1]
        if sname == "Self":
            if self.self_info is None:
                raise Rt2Sa3Error("SelfUnsupported", name_tok[2],
                                  "Self:: outside impl")
            sname = self.self_info[0]
        self.expect("::")
        m = self.expect("ID")
        if (sname, m[1]) not in self.methods:
            raise Rt2Sa3Error("MethodUnsupported", m[2],
                              f"{sname}::{m[1]}")
        info = self.methods[(sname, m[1])]
        if info.get("ambiguous"):
            raise Rt2Sa3Error(
                "TraitMethodAmbiguous", m[2],
                f"{sname}::{m[1]} from traits "
                + ", ".join(info["ambiguous"])
                + "; call Trait::" + m[1] + "(recv, ...)")
        if info.get("ret") == ("vec", "i64"):
            raise Rt2Sa3Error("VecReturnUnsupported", m[2],
                              f"{sname}::{m[1]} impl Vec return")
        if info.get("ret") is not None and \
                info["ret"][0] in NESTED_KINDS:
            raise Rt2Sa3Error(
                "NestedReturnUnsupported", m[2],
                f"{sname}::{m[1]} impl nested return")
        if info.get("ret") is not None and \
                info["ret"][0] in CONT_PREFIX:
            raise Rt2Sa3Error(
                CONT_PREFIX[info["ret"][0]] + "ReturnUnsupported",
                m[2],
                f"{sname}::{m[1]} impl "
                f"{CONT_PREFIX[info['ret'][0]]} return")
        hoisted, wb = [], []
        frame = self._new_call_frame()
        if info["self_kind"] is not None:
            self.expect("(")
            hoisted, wb, _ty = self.qualified_receiver(
                pre, info["self_kind"], sname, m[2],
                f"{sname}::{m[1]}", frame)
            sig = info.get("sig") or [("scalar",)] * info["arity"]
            if sig:
                if not self.accept(","):
                    raise Rt2Sa3Error("CallArity", m[2], m[1])
                args, closures, arg_wb = self._call_args_rest(
                    pre, sig, m[2], f"{sname}::{m[1]}", frame)
            else:
                self.accept(",")
                self.expect(")")
                args, closures, arg_wb = [], [], []
            wb += arg_wb
        else:
            sig = info.get("sig") or [("scalar",)] * info["arity"]
            args, closures, wb = self.call_args(
                pre, sig, m[2], f"{sname}::{m[1]}", frame)
        mangled = info["mangled"]
        if closures:
            if info.get("origin") != "inherent" or \
                    "index" not in info:
                raise Rt2Sa3Error(
                    "DynParamUnsupported", m[2],
                    "dyn/closure param of trait method")
            mangled, slots = self._spec_call(
                ("method", sname, m[1]), f"{sname}_{m[1]}",
                info["index"], sig, closures, sname, m[2],
                f"{sname}::{m[1]}")
            args += slots
        hoisted += args
        if want_payload:
            ename = info["ret"][1]
            return ename, self.payload_call_lines(
                pre, mangled, ename, hoisted, wb)
        # scalar context: call_result_text materialises the
        # aggregate base; atom()/reject_agg_scalar reject it
        # loudly (PayloadValueUnsupported for Option/Result)
        return self.call_result_text(
            pre, mangled, hoisted, info.get("ret"), wb,
            float_width=info.get("float_ret"))

    def _spec_call(self, owner, base, index, sig, closures,
                   impl_struct, line, fname):
        """Specialise a closure/dyn/impl-param callee for this
        call's concrete types; return (mangled, extra slots
        in sig order to append after the ordinary args)."""
        specs = {idx: spec for idx, spec in closures}
        want = [i for i, k in enumerate(sig)
                if k[0] in ("closure", "dyntrait", "boxdynfn")]
        if sorted(specs) != want:
            raise Rt2Sa3Error(
                "DynParamUnsupported", line,
                f"{fname}: specialised params {want} vs "
                f"concrete {sorted(specs)}")
        mangled, _extra = self.specialise_fn(
            owner, base, index, sig, specs,
            impl_struct=impl_struct)
        slots = []
        for idx in want:
            slots += specs[idx][2]
        return mangled, slots

    def free_call(self, pre, t, want_payload=False):
        """Call a defined free fn; cursor is just after the name,
        at '('. Scalar/aggregate form returns the call temp /
        materialised aggregate base text; payload form (fn
        returns Option/Result) returns (ename, slots) via the
        fam-ret ABI. Closure-param fns specialise."""
        name = t[1]
        if name not in self.fns:
            # still parse args so the reject is at the call
            self.next()
            if self.peek()[0] != ")":
                while True:
                    self.expr(pre)
                    if not self.accept(","): break
            self.expect(")")
            raise Rt2Sa3Error("CallUndeclared", t[2], name)
        sig = self.fn_sigs.get(name) or \
            [("scalar",)] * self.fns[name]
        hoisted, closures, wb = self.call_args(
            pre, sig, t[2], name)
        mangled = name
        if name in self.closure_fns:
            info = self.closure_fns[name]
            mangled, slots = self._spec_call(
                ("fn", name), name, info["index"], sig,
                closures, None, t[2], name)
            hoisted = hoisted + slots
        elif closures:
            raise Rt2Sa3Error("ClosureParamUnsupported", t[2], name)
        if want_payload:
            ename = self.fn_ret[name][1]
            return ename, self.payload_call_lines(
                pre, mangled, ename, hoisted, wb)
        # fam-ret: scalar context materialises the aggregate
        # base; atom()/reject_agg_scalar reject it loudly
        return self.call_result_text(
            pre, mangled, hoisted, self.fn_ret.get(name), wb,
            float_width=self.fn_float_ret.get(name))

    def trait_call(self, pre, name_tok, want_payload=False):
        """Trait::method(recv, args): qualified static dispatch,
        resolves same-name methods from several traits. The
        receiver follows the method self kind (&mut place /
        &place or plain / plain). An
        associated fn has no receiver to pick an impl from, so
        Trait::assoc(...) is loud, not guessed. Aggregate
        returns travel the unified fam-ret ABI (info["ret"]),
        exactly like inherent method calls."""
        trait = name_tok[1]
        self.expect("::")
        m = self.expect("ID")
        if m[1] not in self.traits[trait]["methods"]:
            raise Rt2Sa3Error("TraitUnknownMethod", m[2],
                              f"{trait}::{m[1]}")
        tmethod = self.traits[trait]["methods"][m[1]]
        if tmethod["sig"]["self_kind"] is None:
            raise Rt2Sa3Error(
                "TraitAssocCallUnsupported", m[2],
                f"{trait}::{m[1]}: call Struct::{m[1]}(...)")
        self.expect("(")
        frame = self._new_call_frame()
        hoisted, wb, ty = self.qualified_receiver(
            pre, tmethod["sig"]["self_kind"], None, m[2],
            f"{trait}::{m[1]}", frame)
        impl = self.trait_impls.get((trait, ty))
        if impl is None:
            raise Rt2Sa3Error("TraitNotImplemented", m[2],
                              f"{ty} does not implement {trait}")
        info = impl["methods"][m[1]]
        sig = info.get("sig") or [("scalar",)] * info["arity"]
        if sig:
            if not self.accept(","):
                raise Rt2Sa3Error("CallArity", m[2], m[1])
            args, closures, arg_wb = self._call_args_rest(
                pre, sig, m[2], f"{trait}::{m[1]}", frame)
        else:
            self.accept(",")
            self.expect(")")
            args, closures, arg_wb = [], [], []
        wb += arg_wb
        if closures:
            raise Rt2Sa3Error("DynParamUnsupported", m[2],
                              "dyn/closure param of trait method")
        hoisted += args
        if info.get("ret") == ("vec", "i64"):
            raise Rt2Sa3Error("VecReturnUnsupported", m[2],
                              f"{trait}::{m[1]} impl Vec return")
        if info.get("ret") is not None and \
                info["ret"][0] in NESTED_KINDS:
            raise Rt2Sa3Error(
                "NestedReturnUnsupported", m[2],
                f"{trait}::{m[1]} impl nested return")
        if info.get("ret") is not None and \
                info["ret"][0] in CONT_PREFIX:
            raise Rt2Sa3Error(
                CONT_PREFIX[info["ret"][0]] + "ReturnUnsupported",
                m[2],
                f"{trait}::{m[1]} impl "
                f"{CONT_PREFIX[info['ret'][0]]} return")
        if want_payload:
            ename = info["ret"][1]
            return ename, self.payload_call_lines(
                pre, info["mangled"], ename, hoisted, wb)
        return self.call_result_text(
            pre, info["mangled"], hoisted, info.get("ret"), wb,
            float_width=info.get("float_ret"))

    def _call_args_rest(self, pre, sig, line, fname,
                        frame=None):
        """call_args without the opening '(' (already consumed,
        first separator consumed too)."""
        hoisted, closures, writebacks = [], [], []
        frame = frame if frame is not None else \
            self._new_call_frame()
        for idx, kind in enumerate(sig):
            if idx:
                if not self.accept(","):
                    raise Rt2Sa3Error("CallArity", line, fname)
            slots, closure, wb = self._call_arg_one(
                pre, kind, line, fname, frame)
            hoisted += slots
            writebacks += wb
            if closure is not None:
                closures.append((idx, closure))
        self.accept(",")
        self.expect(")")
        return hoisted, closures, writebacks

    def _io_fs_path(self, pre, t, segs):
        """std::fs / std::io path expression (batch8 fam-fs).
        Returns expr text, raises a loud named reject, or
        returns None when the path is not ours to claim (the
        caller rewinds). SA run has NO real file IO (verified
        on oc_main.exe: libc open/read/write/close unknown
        extern to the interpreter; fd_open/fd_read/fd_close
        constant stubs 3/3/0), so every fs path is
        FsUnsupported -- never a virtual filesystem."""
        if segs[:2] == ["std", "fs"] or \
                (segs[:1] == ["fs"] and len(segs) >= 2):
            raise Rt2Sa3Error(
                "FsUnsupported", t[2],
                "::".join(segs) + ": no real file IO in SA "
                "run (verified: libc open/read/write/close "
                "unknown extern, fd_open/fd_read constant "
                "stubs); refusing a virtual filesystem")
        kind_segs = (["std", "io", "ErrorKind"],
                     ["io", "ErrorKind"], ["ErrorKind"])
        err_segs = (["std", "io", "Error"], ["io", "Error"],
                    ["Error"])
        if segs[:-1] in kind_segs and len(segs) >= 2:
            kname = segs[-1]
            if kname not in IO_ERROR_KINDS:
                raise Rt2Sa3Error(
                    "IoErrorKindUnknown", t[2],
                    "ErrorKind::" + kname)
            if self.peek()[0] in ("::", "("):
                raise Rt2Sa3Error(
                    "IoUnsupported", t[2],
                    "ErrorKind::" + kname + " is a value, "
                    "not callable/qualified further")
            return str(IO_ERROR_KINDS[kname])
        if segs[:-1] in err_segs and len(segs) >= 2:
            meth = segs[-1]
            if meth in ("from", "new") and \
                    self.peek()[0] == "(":
                self.next()
                kexpr = self.expr(pre)
                self.reject_agg_scalar(kexpr, t[2],
                                       "Error::" + meth)
                if self.float_of(kexpr) is not None:
                    raise Rt2Sa3Error(
                        "IoUnsupported", t[2],
                        "Error::" + meth + " kind must be an "
                        "ErrorKind code")
                if meth == "new":
                    self.expect(",")
                    # message evaluated (side effects kept)
                    # but not stored: kind-only Error model,
                    # Display/Debug formatting stays loud
                    msg = self.expr(pre)
                    if self.float_of(msg) is not None:
                        raise Rt2Sa3Error(
                            "IoUnsupported", t[2],
                            "Error::new message")
                self.expect(")")
                tmp = self.fresh()
                pre.append(f"let {tmp} = ({kexpr}) + 0")
                self.io_errors.add(tmp)
                return tmp
            raise Rt2Sa3Error(
                "IoUnsupported", t[2],
                "std::io::Error::" + meth + " not modelled "
                "(only Error::from(kind) / Error::new(kind, "
                "msg); no OS errno source in SA run)")
        if segs[:2] == ["std", "io"] or \
                (segs[:1] == ["io"] and len(segs) >= 2):
            raise Rt2Sa3Error(
                "IoUnsupported", t[2],
                "::".join(segs) + " not modelled (only "
                "io::Result/Error/ErrorKind types and "
                "Error::from/new; stdin/stdout/fs IO has no "
                "real backing in SA run)")
        return None

    def primary(self, pre):
        t = self.next()
        if t[0] == "INT":
            return t[1]
        if t[0] == "FLOAT":
            return self.float_literal(pre, t)
        if t[0] in ("STR", "BSTR"):
            return self.literal_string(pre, t)
        if t[0] == "{":
            # block expression { stmts; tail } (batch7, macro
            # {{ ... }} bodies land here): arm_block parses the
            # statements and tail value; result via a temp, float
            # tails keep their width
            self.i -= 1
            lines, val = self.arm_block()
            if val is None:
                pre += lines
                return "(0)"
            tmp = self.fresh()
            pre.append(f"let mut {tmp} = 0")
            pre += lines
            if self.float_of(val) is not None:
                pre.append(f"{tmp} = {self.float_core(val)}")
                self.float_texts[tmp] = self.float_of(val)
            elif self.is_string_text(val) is not None:
                raise Rt2Sa3Error(
                    "StringValueUnsupported", t[2],
                    "block expression string tail not modelled")
            else:
                self.reject_agg_scalar(val, t[2], "block tail")
                pre.append(f"{tmp} = ({val}) + 0")
            return tmp
        if t[0] == "(":
            if self.peek()[0] == ")":
                raise Rt2Sa3Error("UnitUnsupported", t[2])
            saved, self.no_struct_lit = self.no_struct_lit, False
            e = self.expr(pre)
            self.no_struct_lit = saved
            if self.peek()[0] == ",":
                raise Rt2Sa3Error("TupleUnsupported", t[2])
            self.expect(")")
            return f"({e})"
        if t[0] == "[":
            self.i -= 1
            if not self.agg_literal_ahead():
                raise Rt2Sa3Error("ArrayUnsupported", t[2])
            elems = self.agg_elems(pre, "array", t[2])
            return self.materialize_agg(
                pre, ("array", len(elems)), elems)
        if t[0] == "<" and self.peek()[0] == "ID" and \
                self.type_like(self.peek()[1]):
            # <T as Trait>::foo() qualified-self generic path; an
            # expression never starts with a comparison operator
            raise Rt2Sa3Error("GenericUnsupported", t[2], "<... as ...>::")
        if t[0] == "ID":
            name = t[1]
            if name == "if":
                # if-expression in operand position (statement `if`
                # is intercepted in stmt()). Lowering appends
                # statements to `pre`; value is the tmp, +0-wrapped
                # so a following `let x = (tmp + 0)` is an add, not
                # an SA copy/move of the tmp.
                tmp = self.fresh()
                pre.append(f"let mut {tmp} = 0")
                if self.if_expr_into(pre, tmp):
                    # expander emits no end label when both
                    # branches terminate; following code would
                    # fall through in SA. Reject loudly instead.
                    raise Rt2Sa3Error(
                        "IfExprBothArmsDivergeUnsupported", t[2])
                return f"({tmp} + 0)"
            if name in ("true", "false"):
                return "1" if name == "true" else "0"
            if name == "self" and self.self_info is not None:
                return "__rt_self"
            if name == "Self" and self.peek()[0] == "::" and \
                    self.peek(1)[0] == "ID" and \
                    self.peek(2)[0] == "(":
                return self.assoc_call(pre, t)
            if name == "Self" and self.peek()[0] == "::":
                raise Rt2Sa3Error("TraitAssocTypeUnsupported", t[2],
                                  "Self::" + self.peek(1)[1])
            if name in ("self", "Self"):
                # unbindable in rt (let/param self rejected too); a bare
                # self must not pass through as a plain variable.
                raise Rt2Sa3Error("SelfUnsupported", t[2], name)
            if name == "struct":
                raise Rt2Sa3Error("StructUnsupported", t[2], name)
            if name == "match":
                self.i -= 1  # parse_match expects the keyword
                lines, result, arms = self.parse_match(0)
                self.check_match_value(arms)
                pre += lines
                # +0 copy: a bare `let y = __rt_tN` copy of a temp can
                # trip SA move checks; arithmetic read does not.
                return f"({result} + 0)"
            if name in REJECT_KW:
                raise Rt2Sa3Error(REJECT_KW[name], t[2], name)
            if name == "enum":
                raise Rt2Sa3Error("EnumMisplaced", t[2], name)
            if name == "loop":
                # statement / let / assign / return / tail positions are
                # handled in stmt(); nested operands are not lowered
                raise Rt2Sa3Error("LoopExprUnsupported", t[2],
                                  "loop expr only as let/assign/return/tail")
            if name == "for":
                raise Rt2Sa3Error("ForExprUnsupported", t[2])
            if name == "String" and self.peek()[0] == "::" and \
                    self.lookup_local(name) is None:
                self.next()
                m = self.expect("ID")
                if m[1] not in ("from", "new"):
                    raise Rt2Sa3Error("MethodUnsupported", m[2],
                                      f"String::{m[1]}")
                self.expect("(")
                if m[1] == "new":
                    self.expect(")")
                    slots = ["0"] * STR_SLOTS
                    return self.materialize_string(
                        pre, slots, "String")
                src = self.parse_string_expr(pre, "str", m[2],
                                             "String::from")
                self.expect(")")
                return self.copy_string(pre, src, "String")
            if name == "String" and self.lookup_local(name) is None:
                raise Rt2Sa3Error("StringTypeAsValueUnsupported",
                                  t[2], name)
            if name in ("std", "io", "fs", "Error", "ErrorKind") \
                    and self.peek()[0] == "::" and \
                    self.lookup_local(name) is None and \
                    name not in self.structs and \
                    name not in self.enums and \
                    name not in self.fns and \
                    name not in self.traits and \
                    name not in self.aliases:
                # batch8 fam-fs path expressions. Claim only
                # fs/io/Error/ErrorKind paths; anything else
                # (std::vec::Vec::new etc.) rewinds to the
                # ordinary path handling below.
                save_i = self.i
                segs = [name]
                while self.peek()[0] == "::" and \
                        self.peek(1)[0] == "ID":
                    self.next()
                    segs.append(self.next()[1])
                claimed = self._io_fs_path(pre, t, segs)
                if claimed is not None:
                    return claimed
                self.i = save_i
            if self.peek()[0] == "!" and name in (
                    "assert", "debug_assert", "assert_eq",
                    "assert_ne", "panic", "todo", "unimplemented") \
                    and self.lookup_local(name) is None:
                # batch7 fam-floatmacro builtin macros. panic /
                # todo / unimplemented trap (div-by-zero idiom,
                # exit 228; message/format args are not evaluated
                # or printed, registered in REJECTS.md) and yield
                # a dummy 0 that is unreachable. assert checks
                # its condition exactly once and traps when false;
                # debug_assert is checked too (conservative: never
                # silently passes a false condition). A message /
                # format tail is skipped unevaluated, as in Rust
                # where it is only built on failure.
                self.next()  # !
                open_tok = self.next()
                if open_tok[0] not in ("(", "[", "{"):
                    raise Rt2Sa3Error("MacroUnsupported", t[2],
                                      name + "!")
                close = {"(": ")", "[": "]", "{": "}"}[open_tok[0]]
                def skip_to_close():
                    depth = 1
                    while True:
                        tk = self.next()
                        if tk[0] in ("(", "[", "{"):
                            depth += 1
                        elif tk[0] in (")", "]", "}"):
                            depth -= 1
                            if depth == 0:
                                if tk[0] != close:
                                    raise Rt2Sa3Error(
                                        "MacroUnsupported", t[2],
                                        name + "! delimiter")
                                return
                        elif tk[0] == "EOF":
                            raise Rt2Sa3Error("MacroUnsupported",
                                              t[2], name + "!")
                if name in ("panic", "todo", "unimplemented"):
                    # rewind one: skip_to_close counts from the
                    # already-consumed opener
                    skip_to_close()
                    trap = self.fresh()
                    pre.append(f"let {trap} = 1 / 0")
                    return "(0)"
                if name in ("assert", "debug_assert"):
                    cond = self.expr(pre)
                    self.check_scalar(cond, t[2], name + "!")
                    if self.float_of(cond) is not None:
                        raise Rt2Sa3Error(
                            "FloatCondUnsupported", t[2],
                            name + "! on a float condition")
                    if self.accept(","):
                        skip_to_close()
                    else:
                        self.expect(close)
                    self.trap_if(pre, f"({cond}) == 0")
                    return "(0)"
                # assert_eq! / assert_ne!: each side once
                lhs = self.expr(pre)
                self.expect(",")
                rhs = self.expr(pre)
                self.check_scalar(lhs, t[2], name + "!")
                self.check_scalar(rhs, t[2], name + "!")
                if self.accept(","):
                    skip_to_close()
                else:
                    self.expect(close)
                lf, rf = self.float_of(lhs), self.float_of(rhs)
                if (lf is None) != (rf is None):
                    raise Rt2Sa3Error(
                        "FloatTypeMismatch", t[2],
                        name + "! between float and integer")
                if lf is not None:
                    ne = self.float_binop(
                        pre, "!=", lhs, rhs, t[2])
                    self.trap_if(
                        pre, f"({ne}) != 0" if name == "assert_eq"
                        else f"({ne}) == 0")
                else:
                    op = "!=" if name == "assert_eq" else "=="
                    self.trap_if(pre, f"({lhs}) {op} ({rhs})")
                return "(0)"
            if self.peek()[0] == "!":
                if name == "vec" and self.vec_builtin:
                    # vec![..].iter()/.len()/[i]: materialised
                    # Vec temp, atom postfix reads it
                    if self.peek(1)[0] == "[" and \
                            self.toks[self._match_bracket(
                                self.i + 1) + 1][0] in (".", "["):
                        self.i -= 1
                        if self._nested_macro_elem_kind() \
                                is not None:
                            kind0, slots = \
                                self.nested_value_slots(
                                    pre, None, t[2], "atom")
                            return self.materialize_agg(
                                pre, (kind0, "i64"), slots)
                        slots = self.vec_macro_slots(pre, t[2])
                        return self.materialize_agg(
                            pre, ("vec", "i64"), slots)
                    raise Rt2Sa3Error(
                        "VecValueUnsupported", t[2],
                        "vec![..] only as let/assign/arg/return/"
                        "for value")
                raise Rt2Sa3Error("MacroUnsupported", t[2], name + "!")
            if self.peek()[0] == "::":
                # std::mem::replace/size_of/... and
                # std::cmp::Ordering::Less (batch8)
                save0 = self.i
                self.i -= 1
                if self._mem_path_ahead() is not None:
                    return self._mem_call(pre)
                ovar = self._ordering_path_ahead()
                if ovar is not None:
                    if ovar not in ORDERING_VALS:
                        raise Rt2Sa3Error(
                            "EnumVariantUnknown", t[2],
                            f"Ordering::{ovar}")
                    while True:
                        seg = self.next()
                        if seg[1] == ovar:
                            break
                        self.expect("::")
                    return str(ORDERING_VALS[ovar])
                self.i = save0
                # Vec ctor in scalar position: a Vec value, not a
                # scalar (method chain on a temporary Vec included)
                save = self.i
                self.i -= 1
                ctor = self.vec_ctor_ahead()
                cctor = self.cont_ctor_ahead()
                self.i = save
                if ctor is not None:
                    # Vec::new().iter()/.len(): materialised
                    # Vec temp, atom postfix reads it
                    j = save
                    while self.toks[j][0] != "(":
                        j += 1
                    if self.toks[self._match_bracket(j) + 1][0] \
                            == ".":
                        self.i -= 1
                        slots = self.vec_ctor_slots(pre, ctor)
                        return self.materialize_agg(
                            pre, ("vec", "i64"), slots)
                    raise Rt2Sa3Error(
                        "VecValueUnsupported", t[2],
                        f"Vec::{ctor} only as let/assign/arg/"
                        "return/for value")
                if cctor is not None:
                    # std flat-kind ctor temporary (batch8):
                    # Duration::from_millis(1).as_millis(),
                    # Path::new("x").is_absolute(), d + ctor;
                    # bare scalar misuse rejects downstream by
                    # kind (reject_agg_scalar / cond / arg)
                    self.i -= 1
                    kind, slots = self.cont_ctor_slots(pre, cctor)
                    return self.materialize_agg(pre, kind, slots)
                if self.peek(1)[0] == "<":
                    if name in self.generic_fns:
                        return self.generic_call(pre, t, turbofish=True)
                    raise Rt2Sa3Error("TurbofishUnsupported", t[2],
                                      name + "::<...>")
                if name in self.structs and self.peek(1)[0] == "ID" \
                        and self.peek(2)[0] == "(":
                    return self.assoc_call(pre, t)
                if name in self.traits and self.peek(1)[0] == "ID" \
                        and self.peek(2)[0] == "(":
                    return self.trait_call(pre, t)
                if name not in self.enums:
                    if self.peek(1)[0] == "ID" and \
                            self.peek(2)[0] == "(":
                        raise Rt2Sa3Error("PathUnsupported", t[2],
                                          name + "::")
                    raise Rt2Sa3Error("EnumUnknown", t[2], name + "::")
                # qualified variant Color::Green -> sa3 Color.Green
                self.next()
                vt = self.next()
                if vt[0] != "ID":
                    raise Rt2Sa3Error("EnumPathMalformed", vt[2],
                                      f"{name}::{vt[1]!r}")
                if vt[1] not in self.enums[name]:
                    raise Rt2Sa3Error("EnumVariantUnknown", vt[2],
                                      f"{name}::{vt[1]}")
                if self.peek()[0] == "::":
                    raise Rt2Sa3Error("PathUnsupported", self.peek()[2],
                                      f"{name}::{vt[1]}::")
                if name in self.payload_enums:
                    raise Rt2Sa3Error(
                        "PayloadValueUnsupported", vt[2],
                        f"{name}::{vt[1]} only as let/assign/arg/"
                        "match scrutinee value")
                if self.peek()[0] == "(":
                    raise Rt2Sa3Error("EnumVariantCallUnsupported",
                                      self.peek()[2], f"{name}::{vt[1]}")
                return f"{name}.{vt[1]}"
            if self.peek()[0] in ("<", "<<") and \
                    self.generic_call_ahead(self.i):
                raise Rt2Sa3Error("GenericUnsupported", t[2],
                                  name + "<...>")
            if name in self.structs and self.peek()[0] == "{":
                if self.no_struct_lit:
                    # batch7: a literal operand of a comparison /
                    # field / method in a cond is unambiguous for
                    # this token parser (demo 31 derive-Ord shape
                    # `if P{x:1} < P{x:42} {..}`); a bare literal
                    # as the whole cond stays loud
                    after = self.toks[
                        self._match_bracket(self.i) + 1][0]
                    if after not in ("<", "<=", ">", ">=", "==",
                                     "!=", "."):
                        raise Rt2Sa3Error(
                            "StructLiteralInCondUnsupported",
                            t[2], name)
                self.i -= 1  # parse_struct_literal expects the name
                _, lit, given = self.parse_struct_literal(pre)
                tmp = self.fresh()
                pre.append(f"let {tmp} = {lit}")
                self.temp_ty[tmp] = name
                self.temp_given[tmp] = given
                return tmp
            if self.peek()[0] == "(" and name in self.generic_fns \
                    and self.lookup_local(name) is None:
                return self.generic_call(pre, t, turbofish=False)
            if self.peek()[0] == "(" and name in self.mem_imports \
                    and self.lookup_local(name) is None and \
                    name not in self.fns:
                self.i -= 1
                return self._mem_call(pre)
            if self.peek()[0] == "(":
                cinfo = self.resolve_closure(name)
                if cinfo is not None:
                    hoisted, closures, wb = self.call_args(
                        pre, cinfo["sig"], t[2], name)
                    if closures:
                        raise Rt2Sa3Error(
                            "ClosureParamUnsupported", t[2], name)
                    caps = self.hoist_args(
                        pre, self.closure_capture_args(cinfo, t[2]))
                    return self.call_result_text(
                        pre, cinfo["mangled"], caps + hoisted,
                        cinfo.get("ret"), wb)
                if self.lookup_local(name) is not None:
                    raise Rt2Sa3Error("CallShadowedByBinding", t[2], name)
                if name not in self.fns and name in self.enums:
                    raise Rt2Sa3Error("EnumTypeAsValue", t[2], name)
                if name not in self.fns and name in self.variant_of \
                        and self.lookup_local(name) is None:
                    ename = self.variant_of[name][0]
                    if self.is_payload_enum(ename):
                        raise Rt2Sa3Error(
                            "PayloadValueUnsupported", t[2],
                            f"{name}(...) only as let/assign/arg/"
                            "match scrutinee value")
                    raise Rt2Sa3Error("EnumVariantCallUnsupported",
                                      t[2], name)
                return self.free_call(pre, t)
            if name in self.structs and not self.lookup_var(name)[0]:
                raise Rt2Sa3Error("StructTypeAsValueUnsupported", t[2], name)
            self.check_for_scope(name, t[2])
            local = self.lookup_local(name)
            if local is not None:
                if local in self.refs:
                    info = self.refs[local]
                    self.ref_usable(name, local, info, t[2])
                    if self.peek()[0] == "." and \
                            info["kind"] in ("refstruct",
                                             "refmutstruct"):
                        return local  # field/method in atom
                    raise Rt2Sa3Error(
                        "BorrowEscapeUnsupported", t[2],
                        f"{name}: reference value escapes; "
                        f"use *{name} or pass it as a borrow")
                if any(e["mut"] and self._borrow_live(e) and
                       self._root_eq(e["root"],
                                     self.root_of(name))
                       for e in self.live_borrows):
                    raise Rt2Sa3Error(
                        "BorrowAliasUnsupported", t[2],
                        f"{name}: read while a &mut borrow of "
                        "it is live in this scope")
                if local in self.closure_defs:
                    raise Rt2Sa3Error(
                        "ClosureValueUnsupported", t[2],
                        f"{name}: closure only callable or passed "
                        "to a closure-param fn")
                if local in self.dyn_bases:
                    if self.closure_stack and \
                            self.scope_index(name) < \
                            self.closure_stack[-1]["scope_depth"]:
                        raise Rt2Sa3Error(
                            "ClosureCaptureUnsupported", t[2],
                            f"{name}: dyn Trait capture not "
                            "modelled")
                    if self.peek()[0] == ".":
                        return local  # trait method in atom
                    raise Rt2Sa3Error(
                        "DynValueUnsupported", t[2],
                        f"{name}: &dyn "
                        f"{self.dyn_bases[local]} only as "
                        "trait-method receiver or dyn/impl "
                        "argument")
                if local in self.strings:
                    if self.closure_stack and \
                            self.scope_index(name) < \
                            self.closure_stack[-1]["scope_depth"]:
                        raise Rt2Sa3Error(
                            "ClosureCaptureUnsupported", t[2],
                            f"{name}: string capture not modelled")
                    return local  # marker; atom/expr validate use
                if local in self.payloads:
                    if self.peek()[0] in (".", "?") or \
                            self.paren_operand > 0:
                        return local  # method / `?` postfix in atom
                    raise Rt2Sa3Error(
                        "PayloadValueUnsupported", t[2],
                        f"{name}: payload only as let/assign/arg/"
                        "match scrutinee/method receiver")
                if local in self.conts:
                    ckind = self.conts[local]
                    if self.closure_stack and \
                            self.scope_index(name) < \
                            self.closure_stack[-1]["scope_depth"]:
                        raise Rt2Sa3Error(
                            "ClosureCaptureUnsupported", t[2],
                            f"{name}: {CONT_PREFIX[ckind]} "
                            "capture not modelled")
                    return local  # marker; atom/expr/cond/arg
                    # checks name scalar misuse by kind
                if local in self.dynvecs:
                    if self.closure_stack and \
                            self.scope_index(name) < \
                            self.closure_stack[-1]["scope_depth"]:
                        raise Rt2Sa3Error(
                            "ClosureCaptureUnsupported", t[2],
                            f"{name}: Vec<dyn Fn> capture "
                            "not modelled")
                    if self.peek()[0] in (".", "["):
                        return local  # len / v[i](..) in atom
                    raise Rt2Sa3Error(
                        "DynVecValueUnsupported", t[2],
                        f"{name}: Vec<dyn Fn> only as "
                        "v[i](args) / v.len() / push / clear "
                        "(no copy/param/return escape)")
                if local in self.vecs:
                    if self.closure_stack and \
                            self.scope_index(name) < \
                            self.closure_stack[-1]["scope_depth"]:
                        # batch8 fam-dyn (demo 71): Vec/slice
                        # capture is the flat 17-slot snapshot
                        # at closure definition, read-only
                        # inside (marked slice: push/pop/index
                        # -write stay loud, later source
                        # mutation is not seen -- same snapshot
                        # caliber as scalar captures)
                        if self.peek()[0] not in (".", "[", "?"):
                            raise Rt2Sa3Error(
                                "ClosureCaptureUnsupported",
                                t[2],
                                f"{name}: captured Vec only "
                                "as index/method receiver")
                        base = self.capture_value(
                            local, name, t[2],
                            scope_idx=self.scope_index(name),
                            nslots=VEC_SLOTS, ckind="vec")
                        self.vecs[base] = VEC_CAP
                        self.slices.add(base)
                        self.agg_mut[base] = False
                        return base
                    if self.peek()[0] in (".", "[", "?"):
                        return local  # method/index in atom
                    raise Rt2Sa3Error(
                        "SliceValueUnsupported"
                        if local in self.slices
                        else "VecValueUnsupported", t[2],
                        f"{name}: "
                        f"{'&[i64] slice' if local in self.slices else 'Vec'}"
                        " only as let/assign/arg/"
                        "return/for value or method/index "
                        "receiver")
                if local in self.nested:
                    self._nested_capture_check(name, t[2])
                    if self.peek()[0] in (".", "[", "?") or \
                            self.agg_expr_depth > 0:
                        return local
                    raise Rt2Sa3Error(
                        "NestedValueUnsupported", t[2],
                        f"{name}: "
                        f"{NESTED_NAME[self.nested[local]]} "
                        "only as let/assign/arg/return/for "
                        "value or method/index receiver")
                if local in self.float_texts:
                    if self.peek()[0] == ".":
                        return local  # method postfix in atom
                    if self.closure_stack and \
                            self.scope_index(name) < \
                            self.closure_stack[-1]["scope_depth"]:
                        raise Rt2Sa3Error(
                            "FloatCaptureUnsupported", t[2],
                            f"{name}: float capture not modelled")
                    return self.float_copy(pre, local)
                if self.closure_stack and \
                        self.scope_index(name) < \
                        self.closure_stack[-1]["scope_depth"]:
                    if local in self.struct_bases or \
                            local in self.tuples or \
                            local in self.arrays or \
                            local in self.vecs or \
                            local in self.conts:
                        raise Rt2Sa3Error(
                            "ClosureCaptureUnsupported", t[2],
                            f"{name}: aggregate capture not "
                            "modelled")
                    return self.capture_value(
                        local, name, t[2],
                        scope_idx=self.scope_index(name))
                return local
            if name in self.variant_of and \
                    self.is_payload_enum(
                        self.variant_of[name][0]):
                raise Rt2Sa3Error(
                    "PayloadValueUnsupported", t[2],
                    f"{name} only as let/assign/arg/match "
                    "scrutinee value")
            if name in self.enums:
                raise Rt2Sa3Error("EnumTypeAsValue", t[2], name)
            if name in CONT_PREFIX.values() and \
                    self.cont_builtin[name]:
                raise Rt2Sa3Error(
                    name + "TypeAsValueUnsupported", t[2], name)
            # bare variant: known only; unknown names pass through
            return name
        raise Rt2Sa3Error("BadExpression", t[2], repr(t[1]))

    # ---------- statements / blocks
    def block(self, indent, kind="block", seed=None, tail_ok=False):
        """Parse { ... }; seed pre-binds for-variable; tail_ok marks
        fn body (final loop/match is tail value)."""
        self.expect("{")
        lines = []
        seed = seed or {}
        self.scopes.append({k: v[0] for k, v in seed.items()})
        self.binding_kinds.append({k: v[1] for k, v in seed.items()})
        self.env_stack.append({k: None for k in seed})
        saved, self.arm_tail = self.arm_tail, None
        self.block_kinds.append(kind)
        try:
            while self.peek()[0] != "}":
                if self.peek()[0] == "EOF":
                    raise Rt2Sa3Error("UnterminatedBlock", self.peek()[2])
                lines += self.stmt(indent, tail_ok=tail_ok)
        finally:
            self.arm_tail = saved
            self.block_kinds.pop()
        self.expect("}")
        self.env_stack.pop()
        self.binding_kinds.pop()
        self.scopes.pop()
        return lines

    def agg_literal_ahead(self):
        """At '(' or '[': is this a tuple/array literal (top-level
        comma / closing) rather than a parenthesised expr / index?"""
        open_k = self.peek()[0]
        close_k = ")" if open_k == "(" else "]"
        depth, j = 0, self.i
        while j < len(self.toks):
            k = self.toks[j][0]
            if k in ("(", "["):
                depth += 1
            elif k in (")", "]"):
                depth -= 1
                if depth == 0:
                    return open_k == "["
            elif k == "," and depth == 1:
                return True
            elif k in (";", "EOF") and depth == 0:
                return False
            j += 1
        return False

    def let_destructure(self, indent, outer_mut):
        """let (a, mut b) = (e1, e2) / = t ; let [a, b] = [..] / = arr.
        Elements are scalar copies; _ discards (still evaluated)."""
        pad = " " * indent
        open_tok = self.next()
        kind = "tuple" if open_tok[0] == "(" else "array"
        close_k = ")" if kind == "tuple" else "]"
        pats = []
        while self.peek()[0] != close_k:
            pmut = outer_mut or bool(self.accept("ID", "mut"))
            if self.peek()[0] in ("(", "["):
                raise Rt2Sa3Error("DestructureNestedUnsupported",
                                  self.peek()[2])
            pt = self.expect("ID")
            if pt[1] in ("self", "Self", "ref"):
                raise Rt2Sa3Error("SelfUnsupported", pt[2], pt[1])
            pats.append((pt, pmut))
            if not self.accept(","): break
            if self.peek()[0] == close_k: break
        self.expect(close_k)
        if self.accept(":"):
            annot = self.ty()
            if annot != (kind, len(pats)):
                raise Rt2Sa3Error("AggTypeMismatch", open_tok[2],
                                  str(annot))
        self.expect("=")
        pre = []
        if self.peek()[0] in ("(", "[") and self.agg_literal_ahead():
            elems = self.agg_elems(pre, kind, open_tok[2])
        elif self.peek()[0] == "ID" and self.peek(1)[0] == ";" and \
                self.lookup_agg(self.peek()[1])[1] is not None:
            src = self.next()
            sbase, skind, n = self.lookup_agg(src[1])
            if skind != kind:
                raise Rt2Sa3Error("AggTypeMismatch", src[2], src[1])
            elems = [f"{sbase}_{i}" for i in range(n)]
        elif self.agg_call_ahead() is not None or \
                self.at_kw("if") or self.at_kw("match") or \
                self.at_kw("loop"):
            _kind, elems = self.agg_value_elems(
                pre, (kind, len(pats)), open_tok[2], "destructure")
        else:
            raise Rt2Sa3Error("DestructureUnsupported", self.peek()[2],
                              "rhs must be a tuple/array literal, "
                              "aggregate variable or aggregate-"
                              "return call")
        self.expect(";")
        if len(elems) != len(pats):
            raise Rt2Sa3Error("DestructureArity", open_tok[2],
                              f"{len(pats)} patterns vs "
                              f"{len(elems)} elements")
        lines = [pad + l for l in pre]
        for (pt, pmut), e in zip(pats, elems):
            if pt[1] == "_":
                lines.append(f"{pad}let {self.fresh()} = ({e}) + 0")
                continue
            self.env_stack[-1][pt[1]] = None
            emitted = self.declare(pt[1], pt[2], pmut)
            kw = "let mut" if pmut else "let"
            lines.append(f"{pad}{kw} {emitted} = ({e}) + 0")
        return lines

    def stmt(self, indent, tail_ok=False):
        pad = " " * indent
        if self.peek()[0] == "#":
            self.skip_attrs_pub()
            if self.pending_derives:
                tr, line = self.pending_derives[0]
                raise Rt2Sa3Error(
                    "AttributeUnsupported", line,
                    "#[derive(" + tr + ")] only on a struct")
        t = self.peek()
        if t[0] == "ID" and t[1] in REJECT_KW:
            raise Rt2Sa3Error(REJECT_KW[t[1]], t[2], t[1])
        if self.at_kw("enum"):
            raise Rt2Sa3Error("EnumNestedUnsupported", t[2])
        if self.at_kw("struct"):
            raise Rt2Sa3Error("StructDeclNestedUnsupported", t[2])
        if self.at_kw("let"):
            self.next()
            mut = bool(self.accept("ID", "mut"))
            # binding-pattern borrow/ref: `let &r`, `let &mut r`,
            # `let ref r`, `let ref mut r`, `let mut ref r`
            bt = self.peek()
            if bt[0] in ("&", "&&"):
                raise Rt2Sa3Error(
                    "BorrowPatternUnsupported", bt[2],
                    "reference binding pattern")
            if bt[0] == "ID" and bt[1] == "ref":
                raise Rt2Sa3Error("RefUnsupported", bt[2], "ref")
            if bt[0] in ("(", "["):
                return self.let_destructure(indent, mut)
            name = self.expect("ID")
            if name[1] == "mut":
                raise Rt2Sa3Error("BadLet", name[2])
            if name[1] in ("self", "Self"):
                raise Rt2Sa3Error("SelfUnsupported", name[2], name[1])
            annot = self.ty() if self.accept(":") else None
            self.expect("=")
            kw = "let mut" if mut else "let"
            # batch8 fam-dyn bindings: let q: &dyn Fn(..) = &|..|
            # / let f: Box<dyn Fn(..)> = Box::new(|..|) /
            # let d: &dyn Trait = &Sq { .. } (concrete struct
            # snapshot marked dyn; trait methods only)
            if annot is not None and annot[0] == "dyntrait":
                if annot[2] == "impl":
                    raise Rt2Sa3Error(
                        "ImplTraitUnsupported", name[2],
                        "impl Trait in let annotation")
                pre = []
                sname, slots = self.dyn_arg(
                    pre, annot, name[2], name[1],
                    self._new_call_frame())
                self.expect(";")
                emitted = self.declare_struct(
                    name[1], name[2], sname, mut)
                self.dyn_bases[emitted] = annot[1]
                self.dyn_forms[emitted] = annot[2]
                inner = ", ".join(
                    f"{f}: {v}" for (f, _), v in zip(
                        self.structs[sname], slots))
                return [pad + l for l in pre] + [
                    f"{pad}{kw} {emitted} = {sname} "
                    f"{{ {inner} }}"]
            if annot is not None and annot[0] in (
                    "dynfn", "dynbare"):
                raise Rt2Sa3Error(
                    "DynUnsupported", name[2],
                    "bare dyn type is unsized; use &dyn Fn(..) "
                    "/ Box<dyn Fn(..)> / &dyn Trait")
            _cl_ahead = self._closure_form_ahead()
            if (annot is not None and annot[0] in
                    ("closure", "boxdynfn")) or (
                    annot is None and _cl_ahead and
                    self.peek()[0] in ("&", "ID")):
                if not _cl_ahead:
                    raise Rt2Sa3Error(
                        "ClosureTypeMismatch", name[2],
                        name[1] + ": expected closure literal "
                        "/ &closure / Box::new(closure)")
                snap_lines = []
                info = self.closure_arg(name[2], name[1],
                                        snap_lines)
                self.expect(";")
                if annot is not None and \
                        len(info["sig"]) != annot[1]:
                    raise Rt2Sa3Error("ClosureArity", name[2],
                                      name[1])
                if annot is not None and \
                        info.get("ret") != annot[2]:
                    raise Rt2Sa3Error(
                        "ClosureTypeMismatch", name[2],
                        name[1])
                marker = self.fresh().replace("__rt_t",
                                              "__rt_clv")
                if self.scopes:
                    self.scopes[-1][name[1]] = marker
                if self.binding_kinds:
                    self.binding_kinds[-1][name[1]] = "plain"
                self.env_stack[-1][name[1]] = None
                self.closure_defs[marker] = info
                return [pad + l for l in snap_lines]
            if annot is not None and annot[0] == "vecdynfn":
                # Vec<dyn Fn(..)> local binding (batch8):
                # Vec::new / with_capacity / vec![closure, ..]
                pre = []
                base = self.declare_dynvec(
                    name[1], name[2], mut, annot[1], annot[2])
                init = []
                if self.at_kw("vec") and \
                        self.peek(1)[0] == "!":
                    self.next(); self.expect("!")
                    self.expect("[")
                    if self.peek()[0] != "]":
                        while True:
                            if self.peek()[0] == ";":
                                raise Rt2Sa3Error(
                                    "DynVecMacroUnsupported",
                                    name[2],
                                    "vec![closure; n] repeat")
                            info = self.closure_arg(
                                name[2], name[1], pre)
                            init.append(info)
                            if not self.accept(","):
                                break
                            if self.peek()[0] == "]":
                                break
                    self.expect("]")
                    if len(init) > DYNVEC_CAP:
                        raise Rt2Sa3Error(
                            "DynVecCapExceeded", name[2],
                            f"vec![..] with {len(init)} "
                            f"closures past fixed cap "
                            f"{DYNVEC_CAP}")
                elif self.vec_ctor_ahead() in (
                        "new", "with_capacity"):
                    ctor = self.vec_ctor_ahead()
                    # consume path up to assoc name (turbofish
                    # elem type is dyn Fn, not a scalar: skip
                    # the <...> span whole)
                    while True:
                        seg = self.next()
                        if seg[1] == ctor and \
                                self.peek()[0] == "(":
                            break
                        if self.peek()[0] == "::" and \
                                self.peek(1)[0] == "<":
                            self.next()
                            self.i = self._match_angle(self.i) + 1
                            self.expect("::")
                            continue
                        self.expect("::")
                    self.expect("(")
                    if ctor == "with_capacity":
                        e = self.expr(pre)
                        self.check_scalar_text(e, name[2])
                        nv = self.fresh()
                        pre.append(f"let {nv} = ({e}) + 0")
                        self.trap_if(
                            pre,
                            f"({nv} < 0) | "
                            f"({nv} > {DYNVEC_CAP})")
                    self.expect(")")
                else:
                    raise Rt2Sa3Error(
                        "DynVecCopyUnsupported", name[2],
                        name[1] + ": Vec<dyn Fn(..)> only "
                        "from Vec::new / with_capacity / "
                        "vec![closure, ..] (no copy/param/"
                        "return escape)")
                self.expect(";")
                lines = [pad + l for l in pre]
                lines.append(
                    f"{pad}let mut {base}_0 = {len(init)}")
                for i in range(DYNVEC_CAP):
                    if i < len(init):
                        caps_pre = []
                        caps = self.dynvec_push(
                            caps_pre, base, init[i], name[2])
                        lines += [pad + l for l in caps_pre]
                        tag = self.dynvecs[base][
                            "closures"].index(init[i]) + 1
                        lines.append(
                            f"{pad}let mut "
                            f"{self._dynvec_slot(base, i, 0)}"
                            f" = {tag}")
                        for j in range(DYNVEC_CAPCAP):
                            v = caps[j] if j < len(caps) \
                                else "0"
                            lines.append(
                                f"{pad}let mut "
                                f"{self._dynvec_slot(base, i, j + 1)}"
                                f" = {v} + 0")
                    else:
                        for j in range(DYNVEC_ELEM_SLOTS):
                            lines.append(
                                f"{pad}let mut "
                                f"{self._dynvec_slot(base, i, j)}"
                                " = 0")
                return lines
            # batch6: borrow binding let r = &x / &mut x / &p /
            # s (copy shared, move &mut) / &*s; &str flat copy
            # keeps the batch5 string path below
            if annot is not None and annot[0] in REF_KINDS:
                return self.borrow_bind_lines(
                    pad, name[1], name[2], mut, annot)
            if self.peek()[0] in ("&", "&&") and not \
                    self._str_ahead_at(self.i + 1) and not \
                    self.slice_value_ahead() and not \
                    (annot is not None and annot[0] == "slice"):
                # &v/&a/&[..]/&v[lo..hi] is a fam-cont-b slice
                # snapshot binding, not a borrow alias; the
                # aggregate path below claims it (annot mismatch
                # included). &v[idx] stays a borrow-place reject.
                return self.borrow_bind_lines(
                    pad, name[1], name[2], mut, annot)
            if self.peek()[0] == "ID" and \
                    self.peek(1)[0] == ";" and \
                    self.lookup_ref(self.peek()[1])[0] is not None:
                return self.borrow_bind_lines(
                    pad, name[1], name[2], mut, annot)
            if self.peek()[0] == "*" and \
                    self.peek(1)[0] == "ID" and \
                    self.peek(2)[0] == ";":
                _m, _info = self.lookup_ref(self.peek(1)[1])
                if _info is not None and _info["kind"] in (
                        "refstruct", "refmutstruct"):
                    if annot is not None and annot != (
                            "struct", _info["sname"]):
                        raise Rt2Sa3Error(
                            "BorrowTypeMismatch", name[2],
                            name[1])
                    self.next()
                    src = self.next()
                    self.expect(";")
                    self.ref_usable(src[1], _m, _info, src[2])
                    pre = []
                    slots = self.struct_fields_read(
                        pre, _info["target"], _info["sname"])
                    slots = self.hoist_args(pre, slots)
                    emitted = self.declare_struct(
                        name[1], name[2], _info["sname"], mut)
                    inner = ", ".join(
                        f"{f}: {v}" for (f, _), v in zip(
                            self.structs[_info["sname"]],
                            slots))
                    return [pad + l for l in pre] + [
                        f"{pad}{kw} {emitted} = "
                        f"{_info['sname']} {{ {inner} }}"]
            # batch4: closure literal binding
            if self.peek()[0] in ("|", "||") or \
                    (self.at_kw("move") and
                     self.peek(1)[0] in ("|", "||")):
                if annot is not None and annot[0] != "closure":
                    raise Rt2Sa3Error("ClosureTypeMismatch", name[2],
                                      name[1])
                snap_lines = []
                info = self.parse_closure_literal(snap_lines)
                self.expect(";")
                if annot is not None and \
                        len(info["sig"]) != annot[1]:
                    raise Rt2Sa3Error("ClosureArity", name[2],
                                      name[1])
                if annot is not None and len(annot) > 2 and \
                        info.get("ret") != annot[2]:
                    raise Rt2Sa3Error("ClosureTypeMismatch",
                                      name[2], name[1])
                marker = self.fresh().replace("__rt_t", "__rt_clv")
                if self.scopes:
                    self.scopes[-1][name[1]] = marker
                if self.binding_kinds:
                    self.binding_kinds[-1][name[1]] = "plain"
                self.env_stack[-1][name[1]] = None
                self.closure_defs[marker] = info
                return [pad + l for l in snap_lines]
            if annot is not None and annot[0] == "closure":
                raise Rt2Sa3Error("ClosureTypeMismatch", name[2],
                                  name[1] + ": expected closure "
                                  "literal")
            # batch5: string binding (literal / copy / from /
            # to_string / string-returning call / concat)
            if annot is not None and annot[0] != "string" and \
                    self.string_let_ahead():
                raise Rt2Sa3Error("StringTypeMismatch", name[2],
                                  f"{name[1]}: string initializer "
                                  f"for {annot[0]} annotation")
            # batch5: aggregate binding -- annotated aggregate
            # (literal/ctor/var/call/if/match/loop value) or an
            # unannotated aggregate-return call (kind inferred).
            # Payload kinds included: Option/Result/custom enum
            # bindings travel this same fam-ret path; the
            # payload branch below catches ctor/var forms the
            # ahead-scan does not claim.
            if annot is not None and annot[0] != "vec" and \
                    annot[0] not in NESTED_KINDS and \
                    self.vec_value_terminator() == ";":
                raise Rt2Sa3Error("VecTypeMismatch", name[2],
                                  f"{name[1]}: {annot[0]} "
                                  "annot vs Vec value")
            if annot is not None and \
                    annot[0] not in NESTED_KINDS and \
                    self.nested_value_terminator() == ";":
                raise Rt2Sa3Error(
                    "NestedTypeMismatch", name[2],
                    f"{name[1]}: {annot[0]} annot vs nested "
                    "container value")
            for _ck in CONT_PREFIX:
                if annot is not None and annot[0] != _ck and \
                        not ({annot[0], _ck} <=
                             {"btreemap", "btreestr"}) and \
                        not (annot[0] == "path" and
                             _ck == "pathbuf") and \
                        self.cont_value_terminator(_ck) == ";":
                    raise Rt2Sa3Error(
                        CONT_PREFIX[_ck] + "TypeMismatch",
                        name[2],
                        f"{name[1]}: {annot[0]} annot vs "
                        f"{CONT_PREFIX[_ck]} value")
            if annot is not None and annot[0] != "slice" and \
                    self.slice_value_terminator() == ";":
                raise Rt2Sa3Error("SliceTypeMismatch", name[2],
                                  f"{name[1]}: {annot[0]} "
                                  "annot vs &[i64] value")
            ahead = self.agg_call_ahead()
            if (annot is not None and annot[0] in self.AGG_KINDS) or \
                    self.nested_value_terminator() == ";" or \
                    self.nested_elem_terminator() == ";" or \
                    self.vec_value_terminator() == ";" or \
                    self.cont_value_terminator() == ";" or \
                    (self.cont_ahead_kind() == "duration" and
                     self.cont_value_terminator() in
                     ("+", "-", "*", "/")) or \
                    (self.cont_ahead_kind() in
                     ("duration", "path", "pathbuf") and
                     self.cont_value_terminator() == ".") or \
                    self.slice_value_terminator() == ";" or \
                    (ahead is not None and
                     self.toks[ahead[1]][0] == ";"):
                if annot is not None and \
                        annot[0] not in self.AGG_KINDS:
                    raise Rt2Sa3Error(
                        {"payload": "PayloadTypeMismatch",
                         "struct": "StructTypeMismatch",
                         "string": "StringTypeMismatch",
                         "vec": "VecTypeMismatch",
                         "hashmap": "HashMapTypeMismatch",
                         "hashset": "HashSetTypeMismatch"}.get(
                            ahead[0][0] if ahead else "",
                            "AggTypeMismatch"),
                        name[2],
                        f"{name[1]}: aggregate value vs scalar "
                        "annotation")
                pre = []
                kind, slots = self.agg_value_elems(
                    pre, annot if annot is not None else None,
                    name[2], name[1])
                self.expect(";")
                return self.agg_bind_value(
                    pad, kw, name[1], name[2], mut, kind, pre,
                    slots)
            # batch4/5: payload binding (ctor / unit / var copy /
            # Option/Result-returning call)
            if annot is None and \
                    self.string_let_ahead():
                pre = []
                want = annot[1] if annot and \
                    annot[0] == "string" else None
                src = self.parse_string_expr(pre, want, name[2],
                                             name[1])
                self.expect(";")
                kind = want or self.strings[src]
                base = self.declare_string(name[1], name[2], kind,
                                           mut)
                return self.agg_bind_lines(
                    pad, kw, base, pre, self.string_slots(src))
            # batch4: payload binding (ctor / unit / var copy)
            if (annot is not None and annot[0] == "payload") or \
                    self.payload_value_start() == ";":
                if annot is not None and annot[0] != "payload":
                    raise Rt2Sa3Error(
                        "PayloadTypeMismatch", name[2],
                        f"{name[1]}: payload value bound to a "
                        f"{annot[0]} annotation")
                pre = []
                want = annot[1] if annot and \
                    annot[0] == "payload" else None
                ename, slots = self.payload_value_elems(
                    pre, want, name[2], name[1])
                self.expect(";")
                base = self.declare_payload(name[1], name[2],
                                            ename, mut)
                return self.agg_bind_lines(pad, kw, base, pre,
                                           slots)
            # batch4: struct copy let q = p;
            if self.peek()[0] == "ID" and self.peek(1)[0] == ";" and \
                    self.lookup_var(self.peek()[1])[1] is not None:
                src = self.peek()
                sname = self.lookup_var(src[1])[1]
                if annot is not None and \
                        annot != ("struct", sname):
                    raise Rt2Sa3Error("StructTypeMismatch", name[2],
                                      name[1])
                pre = []
                elems = self.struct_arg_elems(pre, sname, name[2],
                                              name[1])
                self.expect(";")
                emitted = self.declare_struct(name[1], name[2],
                                              sname, mut)
                inner = ", ".join(
                    f"{f}: {v}" for (f, _), v in
                    zip(self.structs[sname], elems))
                return [pad + l for l in pre] + \
                    [f"{pad}{kw} {emitted} = {sname} "
                     f"{{ {inner} }}"]
            if self.peek()[0] in ("(", "[") and \
                    self.agg_literal_ahead():
                kind = "tuple" if self.peek()[0] == "(" else "array"
                pre = []
                elems = self.agg_elems(pre, kind, name[2])
                self.expect(";")
                if annot is not None and annot != (kind, len(elems)):
                    raise Rt2Sa3Error("AggTypeMismatch", name[2],
                                      f"{name[1]}: {annot} vs "
                                      f"{kind} {len(elems)}")
                base = self.declare_agg(name[1], name[2], kind,
                                        len(elems), mut)
                return self.agg_bind_lines(pad, kw, base, pre, elems)
            if self.peek()[0] == "ID" and \
                    self.peek(1)[0] == ";" and \
                    self.lookup_agg(self.peek()[1])[1] is not None:
                src = self.next()
                self.expect(";")
                sbase, kind, n = self.lookup_agg(src[1])
                if annot is not None and annot != (kind, n):
                    raise Rt2Sa3Error("AggTypeMismatch", name[2], name[1])
                base = self.declare_agg(name[1], name[2], kind, n, mut)
                return [f"{pad}{kw} {base}_{i} = {sbase}_{i} + 0"
                        for i in range(n)]
            if annot is not None and annot[0] in ("tuple", "array"):
                raise Rt2Sa3Error("AggTypeMismatch", name[2],
                                  f"{name[1]} annotated {annot[0]} "
                                  "but initializer is not one")
            if self.at_kw("loop"):
                if annot is not None and annot[0] == "struct":
                    raise Rt2Sa3Error("StructTypeMismatch", name[2],
                                      name[1])
                lines, result, _ = self.loop_lines(indent, demand_value=True)
                self.expect(";")
                self.env_stack[-1][name[1]] = None
                emitted = self.declare(name[1], name[2], mut)
                return lines + [f"{pad}{kw} {emitted} = ({result} + 0)"]
            pre = []
            if self.at_struct_literal():
                sname, lit, given = self.parse_struct_literal(pre)
                self.expect(";")
                if annot is not None and annot != ("struct", sname):
                    raise Rt2Sa3Error("StructTypeMismatch", name[2],
                                      f"{name[1]}: {annot[1]} vs {sname}")
                emitted = self.declare_struct(name[1], name[2],
                                              sname, mut)
                return [pad + l for l in pre] + \
                    [f"{pad}{kw} {emitted} = {lit}"]
            e = self.expr(pre)   # initializer sees the outer binding
            self.expect(";")
            self.check_scalar(e, name[2], name[1])
            if (annot is not None and annot[0] == "float") or \
                    self.float_of(e) is not None:
                if annot is not None and annot[0] != "float":
                    raise Rt2Sa3Error(
                        "FloatTypeMismatch", name[2],
                        f"{name[1]}: float initializer for "
                        f"{annot[0]} annotation")
                if annot is not None:
                    width = annot[1]
                    core = self.coerce_float(pre, e, width,
                                             name[2], name[1])
                else:
                    width = self.float_of(e)
                    if width == "flex":
                        width = "f64"
                    core = self.float_core(e)
                self.env_stack[-1][name[1]] = None
                emitted = self.declare_float(name[1], name[2],
                                             mut, width)
                return [pad + l for l in pre] + \
                    [f"{pad}{kw} {emitted} = {core}"]
            if self.payload_of_text(e)[0]:
                raise Rt2Sa3Error("PayloadValueUnsupported",
                                  name[2], e)
            if self.vec_of_text(e):
                raise Rt2Sa3Error(
                    "SliceValueUnsupported"
                    if self.vec_of_text(e) in self.slices
                    else "VecValueUnsupported", name[2], e)
            if e.strip().strip("()") in self.nested:
                raise Rt2Sa3Error(
                    "NestedValueUnsupported", name[2], e)
            if self.cont_of_text(e) is not None:
                raise Rt2Sa3Error(
                    CONT_PREFIX[self.cont_of_text(e)] +
                    "ValueUnsupported", name[2], e)
            ety = self.ty_of(e)
            if annot is not None and \
               (annot[0] == "struct") != (ety is not None) or \
               annot is not None and annot[0] == "struct" and \
               annot[1] != ety:
                raise Rt2Sa3Error("StructTypeMismatch", name[2], name[1])
            if ety is not None:
                m = re.fullmatch(r"\(*(__rt_t\d+)\)*", e.strip())
                core = m.group(1) if m else None
                if core and self.temp_ty.get(core) == ety and pre and \
                   pre[-1].startswith(f"let {core} = {ety} {{"):
                    emitted = self.declare_struct(
                        name[1], name[2], ety, mut)
                    pre[-1] = f"{kw} {emitted} = " + \
                        pre[-1][len(core) + 7:]
                    return [pad + l for l in pre]
                raise Rt2Sa3Error("StructCopyUnsupported", name[2], e)
            if self.agg_kind_of_text(e) is not None:
                raise Rt2Sa3Error("AggTypeMismatch", name[2],
                                  f"{name[1]}: aggregate value "
                                  "bound as scalar")
            self.env_stack[-1][name[1]] = None
            emitted = self.declare(name[1], name[2], mut)
            if (annot is not None and annot[0] == "ioerror") or \
                    e.strip().strip("()") in self.io_errors:
                self.io_errors.add(emitted)
            if pre and re.fullmatch(r"__rt_t\d+", e) and \
               pre[-1].startswith(f"let {e} = "):
                pre[-1] = f"{kw} {emitted} = " + pre[-1][len(e) + 7:]
                return [pad + l for l in pre]
            return [pad + l for l in pre] + [f"{pad}{kw} {emitted} = {e}"]
        if self.at_kw("const"):
            self.next()
            name = self.expect("ID")
            if name[1] in ("self", "Self"):
                raise Rt2Sa3Error("SelfUnsupported", name[2], name[1])
            if name[1] == "ref":
                raise Rt2Sa3Error("RefUnsupported", name[2], "ref")
            if self.accept(":"):
                akind = self.ty()[0]
                if akind == "float":
                    raise Rt2Sa3Error("FloatConstUnsupported",
                                      name[2],
                                      "const float not modelled")
                if akind == "struct":
                    raise Rt2Sa3Error("StructConstUnsupported",
                                      name[2])
                if akind == "string":
                    raise Rt2Sa3Error("StringConstUnsupported",
                                      name[2])
                if akind == "vec":
                    raise Rt2Sa3Error("VecConstUnsupported", name[2])
                if akind in NESTED_KINDS:
                    raise Rt2Sa3Error(
                        "NestedConstUnsupported", name[2])
                if akind in CONT_PREFIX:
                    raise Rt2Sa3Error(
                        CONT_PREFIX[akind] + "ConstUnsupported",
                        name[2])
                if akind == "slice":
                    raise Rt2Sa3Error("SliceConstUnsupported",
                                      name[2])
                if akind == "payload":
                    raise Rt2Sa3Error("PayloadConstUnsupported",
                                      name[2])
                if akind in REF_KINDS:
                    raise Rt2Sa3Error(
                        "BorrowConstUnsupported", name[2],
                        "const reference")
            self.expect("=")
            if self.peek()[0] in ("&", "&&"):
                raise Rt2Sa3Error(
                    "BorrowConstUnsupported", name[2],
                    "const borrow initializer")
            if self.vec_value_terminator() == ";":
                raise Rt2Sa3Error("VecConstUnsupported", name[2])
            if self.nested_value_terminator() == ";":
                raise Rt2Sa3Error(
                    "NestedConstUnsupported", name[2])
            for _ck in CONT_PREFIX:
                if self.cont_value_terminator(_ck) == ";":
                    raise Rt2Sa3Error(
                        CONT_PREFIX[_ck] + "ConstUnsupported",
                        name[2])
            pre = []
            sc_before = self.sc_count
            nm = self.match_count
            e = self.expr(pre)
            self.expect(";")
            if self.float_of(e) is not None:
                raise Rt2Sa3Error("FloatConstUnsupported",
                                  name[2],
                                  "const float not modelled")
            if self.is_string_text(e):
                raise Rt2Sa3Error("StringConstUnsupported", name[2])
            if self.ty_of(e) is not None:
                raise Rt2Sa3Error("StructConstUnsupported", name[2])
            if pre:
                if self.match_count > nm:
                    raise Rt2Sa3Error("MatchInConstUnsupported", name[2])
                raise Rt2Sa3Error(
                    "ConstShortCircuitUnsupported"
                    if self.sc_count > sc_before else
                    "ConstCallUnsupported", name[2])
            self.consts.add(name[1])
            if re.fullmatch(r"-?\d+", e.strip()):
                self.const_vals[name[1]] = int(e.strip())
            self.env_stack[-1][name[1]] = None
            emitted = self.declare(name[1], name[2], False)
            q = re.fullmatch(r"([A-Za-z_][A-Za-z0-9_]*)\."
                             r"([A-Za-z_][A-Za-z0-9_]*)", e)
            if q and q.group(1) in self.enums:
                return [f"{pad}const {emitted} = "
                        f"{self.enums[q.group(1)][q.group(2)]}"]
            if e in self.variant_of:
                return [f"{pad}const {emitted} = {self.variant_of[e][1]}"]
            if any(re.search(rf"\b{re.escape(v)}\b", e)
                   for v in self.variant_of) or \
               any(f"{en}." in e for en in self.enums):
                return [f"{pad}let {emitted} = {e}"]
            return [f"{pad}const {emitted} = {e}"]
        if self.at_kw("return"):
            self.next()
            rctx = self.current_ret_ctx()
            if self.accept(";"):
                if rctx is not None and rctx["kind"] is not None:
                    # fam-try vocabulary for Option/Result,
                    # fam-ret vocabulary for other aggregates
                    raise Rt2Sa3Error(
                        "PayloadReturnUnsupported"
                        if self.cur_ret is not None
                        else "StringTypeMismatch"
                        if rctx["kind"][0] == "string"
                        else "VecReturnUnsupported"
                        if rctx["kind"][0] == "vec"
                        else "NestedReturnUnsupported"
                        if rctx["kind"][0] in NESTED_KINDS
                        else CONT_PREFIX[rctx["kind"][0]] +
                        "ReturnUnsupported"
                        if rctx["kind"][0] in CONT_PREFIX
                        else "ReturnTypeMismatch", t[2],
                        f"bare return in "
                        f"{self.agg_kind_name(rctx['kind'])}-"
                        "returning fn")
                return [f"{pad}return 0"]
            if self.vec_value_terminator() == ";" and \
                    (rctx is None or rctx["kind"] != ("vec", "i64")) \
                    and not (rctx is not None and
                             rctx["kind"] is not None and
                             rctx["kind"][0] in NESTED_KINDS):
                raise Rt2Sa3Error("VecReturnUnsupported", t[2],
                                  "Vec return outside a "
                                  "Vec-returning fn")
            if self.nested_value_terminator() == ";" and \
                    (rctx is None or rctx["kind"] is None or
                     rctx["kind"][0] not in NESTED_KINDS):
                raise Rt2Sa3Error(
                    "NestedReturnUnsupported", t[2],
                    "nested container return outside a "
                    "nested-returning fn")
            for _ck in CONT_PREFIX:
                if self.cont_value_terminator(_ck) == ";" and \
                        (rctx is None or
                         rctx["kind"] != (_ck, "i64")) and \
                        not (rctx is not None and
                             rctx["kind"] is not None and
                             ({rctx["kind"][0], _ck} <=
                              {"btreemap", "btreestr"} or
                              {rctx["kind"][0], _ck} <=
                              {"path", "pathbuf"})):
                    raise Rt2Sa3Error(
                        CONT_PREFIX[_ck] + "ReturnUnsupported",
                        t[2],
                        f"{CONT_PREFIX[_ck]} return outside a "
                        f"{CONT_PREFIX[_ck]}-returning fn")
            if self.slice_value_terminator() == ";":
                raise Rt2Sa3Error(
                    "SliceReturnUnsupported", t[2],
                    "&[i64] return not modelled")
            if self.peek()[0] in ("|", "||") or \
                    (self.at_kw("move") and
                     self.peek(1)[0] in ("|", "||")):
                raise Rt2Sa3Error("ClosureReturnUnsupported", t[2])
            if self.peek()[0] in ("&", "&&") or (
                    self.peek()[0] == "ID" and
                    self.lookup_ref(self.peek()[1])[0]
                    is not None and self.peek(1)[0] == ";"):
                raise Rt2Sa3Error(
                    "BorrowReturnUnsupported", t[2],
                    "reference return is frozen")
            if rctx is not None and rctx["kind"] is not None:
                # aggregate return (struct/payload/tuple/array/
                # string, incl. Option/Result ctor/var/call/
                # if/match/loop values) via fam-ret flattening
                pre = []
                _kind, slots = self.agg_value_elems(
                    pre, rctx["kind"], t[2], "return")
                self.expect(";")
                return self.agg_return_lines(pad, pre, slots, rctx)
            if self.at_kw("loop"):
                lines, result, _ = self.loop_lines(indent, demand_value=True)
                self.expect(";")
                return lines + [f"{pad}return {result}"]
            if self.payload_value_start() == ";":
                # return Some(v) / None / Ok(v) / Err(e) / o / f();
                # from a scalar fn (fam-try reject vocabulary)
                raise Rt2Sa3Error(
                    "PayloadReturnUnsupported", t[2],
                    "payload value returned from a scalar fn")
            pre = []
            e = self.expr(pre)
            self.expect(";")
            ak = self.agg_kind_of_text(e)
            if ak is not None:
                raise Rt2Sa3Error(
                    self.agg_return_reject_name(ak),
                    t[2], e)
            return self.ret_lines(pad, pre, e)
        if self.at_kw("if"):
            return self.if_stmt(indent)
        if self.at_kw("while"):
            self.next()
            pre = []
            self.no_struct_lit = True
            cond = self.expr(pre)
            self.no_struct_lit = False
            self.reject_agg_cond(cond, t[2])
            self.ctx.append({"kind": "while"})
            try:
                body = self.block(indent + 1)
            finally:
                self.ctx.pop()
            if not pre:
                return [f"{pad}while ({cond}) != 0 {{"] + body + [f"{pad}}}"]
            # Condition has calls/&&/||: it must be re-evaluated
            # every iteration, so it cannot hoist above the loop.
            # `while 1` + cond-check break at the top; `continue`
            # in the body jumps to the loop head, re-running the
            # check; `break` still exits the same loop.
            lines = [f"{pad}while 1 == 1 {{"]
            lines += [pad + " " + l for l in pre]
            lines.append(f"{pad} if ({cond}) == 0 {{")
            lines.append(f"{pad}  break")
            lines.append(f"{pad} }}")
            lines += body
            lines.append(f"{pad}}}")
            return lines
        if self.at_kw("loop"):
            rctx = self.current_ret_ctx()
            if self.arm_tail is not None:
                agg_kind = self.arm_tail.get("kind")
            elif rctx is not None:
                agg_kind = rctx["kind"]
            else:
                agg_kind = None
            lines, result, ctx = self.loop_lines(
                indent, agg_kind=agg_kind)
            if self.accept(";"):
                return lines
            if tail_ok and self.peek()[0] == "}":
                if ctx["bare_break"] and not ctx["value_break"]:
                    raise Rt2Sa3Error("LoopExprNoValue", t[2],
                                      "tail loop breaks without a value")
                if agg_kind is not None:
                    # incl. Option/Result loop tail (break agg
                    # value); fam-try rejected this, fam-ret
                    # flattening eats it
                    return lines + self.agg_return_lines(
                        pad, [], result, rctx)
                return lines + [f"{pad}return {result}"]
            if self.arm_tail is not None and self.peek()[0] == "}":
                if ctx["bare_break"] and not ctx["value_break"]:
                    raise Rt2Sa3Error("LoopExprNoValue", t[2],
                                      "arm tail loop breaks without a value")
                self.arm_tail["has_value"] = True
                if agg_kind is not None:
                    return lines + self.agg_assign_slots_lines(
                        pad, self.arm_tail["result"], result)
                return lines + [f"{pad}{self.arm_tail['result']} = "
                                f"({result} + 0)"]
            return lines
        if self.at_kw("for"):
            lines = self.for_stmt(indent)
            self.accept(";")
            return lines
        if self.at_kw("match"):
            rctx = self.current_ret_ctx()
            if self.arm_tail is not None:
                agg_kind = self.arm_tail.get("kind")
            elif rctx is not None:
                agg_kind = rctx["kind"]
            else:
                agg_kind = None
            lines, result, arms = self.parse_match(
                indent, agg_kind=agg_kind)
            if self.accept(";"):
                return lines
            if self.peek()[0] == "}" and (self.arm_tail is not None
                    or (self.block_kinds
                        and self.block_kinds[-1] == "fn")):
                if self.arm_tail is not None:
                    self.arm_tail["has_value"] = True
                    self.arm_tail["pending"].append(arms)
                    if agg_kind is not None:
                        return lines + \
                            self.agg_assign_slots_lines(
                                pad, self.arm_tail["result"],
                                result)
                    return lines + [f"{pad}{self.arm_tail['result']} = "
                                    f"({result} + 0)"]
                self.check_match_value(arms)
                if agg_kind is not None:
                    # incl. Option/Result match tail: agg arms
                    # assign result slots (init 0), arms that
                    # return the payload make this filler
                    # unreachable but SA-closed
                    return lines + self.agg_return_lines(
                        pad, [], result, rctx)
                return lines + [f"{pad}return {result}"]
            return lines
        if self.at_kw("break"):
            return self.break_stmt(indent)
        if self.at_kw("continue"):
            line = self.next()[2]; self.expect(";")
            return self.continue_lines(indent, line)
        # batch7: nested mutating statements
        _nested_lines = self.nested_stmt(pad, t)
        if _nested_lines is not None:
            return _nested_lines
        # batch5: Vec index write v[idx] op= e (bounded by len)
        if t[0] == "ID" and self.peek(1)[0] == "[" and \
                self.lookup_vec_var(t[1]):
            depth, j = 0, self.i + 1
            while j < len(self.toks):
                if self.toks[j][0] == "[": depth += 1
                elif self.toks[j][0] == "]":
                    depth -= 1
                    if depth == 0: break
                j += 1
            if self.toks[j + 1][0] in ("=",) + COMPOUND_ALL:
                base = self.lookup_vec_var(t[1])
                self.check_vec_mut(base, t[2], "index write")
                if self.closure_stack and \
                        self.scope_index(t[1]) < \
                        self.closure_stack[-1]["scope_depth"]:
                    raise Rt2Sa3Error(
                        "ClosureCaptureUnsupported", t[2],
                        f"{t[1]}: Vec capture not modelled")
                self.next(); self.next()  # name [
                idx_pre = []
                idx = self.expr(idx_pre)
                self.check_scalar_text(idx, t[2])
                self.expect("]")
                op = self.next()[0]
                pre = []
                e = self.expr(pre)
                self.check_scalar_text(e, t[2])
                self.expect(";")
                lines = [pad + l for l in idx_pre]
                if re.fullmatch(r"\d+", idx.strip()):
                    i = int(idx.strip())
                    if i >= VEC_CAP:
                        raise Rt2Sa3Error("VecIndexOutOfBounds",
                                          t[2],
                                          f"{i} >= cap {VEC_CAP}")
                    lines += [pad + l for l in pre]
                    trap_pre = []
                    self.trap_if(trap_pre, f"{i} >= {base}_0")
                    lines = [pad + l for l in idx_pre] + \
                        [pad + l for l in trap_pre] + \
                        [pad + l for l in pre]
                    target = f"{base}_{i + 1}"
                    if op in COMPOUND_EXPAND:
                        lines.append(
                            f"{pad}{target} = {target} "
                            f"{COMPOUND_EXPAND[op]} ({e})")
                    elif op == "=":
                        lines.append(f"{pad}{target} = ({e}) + 0")
                    else:
                        lines.append(f"{pad}{target} {op} {e}")
                    return lines
                idxv = idx
                if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", idxv):
                    idxv = self.fresh()
                    lines.append(f"{pad}let {idxv} = {idx}")
                lines += [pad + l for l in pre]
                val = e
                if op != "=":
                    sel_pre = []
                    cur = self.vec_select(sel_pre, base, idxv, t[2])
                    lines += [pad + l for l in sel_pre]
                    bop = COMPOUND_EXPAND.get(op, op[:-1])
                    val = f"({cur}) {bop} ({e})"
                valv = self.fresh()
                lines.append(f"{pad}let {valv} = {val}")
                ok = self.fresh_flag()
                lines.append(f"{pad}let mut {ok} = 0")
                for i in range(VEC_CAP):
                    lines.append(f"{pad}if {idxv} == {i} {{")
                    lines.append(f"{pad} if {i} < {base}_0 {{")
                    lines.append(f"{pad}  {base}_{i + 1} = "
                                 f"{valv} + 0")
                    lines.append(f"{pad}  {ok} = 1")
                    lines.append(f"{pad} }}")
                    lines.append(f"{pad}}}")
                trap = self.fresh()
                lines.append(f"{pad}if {ok} == 0 {{")
                lines.append(f"{pad} let {trap} = 1 / 0")
                lines.append(f"{pad}}}")
                return lines
        # batch6: cont index write m[k] op= e is loud (use
        # insert); m.clear(); / s.clear(); statement
        if t[0] == "ID" and self.peek(1)[0] == "[" and \
                self.lookup_cont_var(t[1])[0]:
            depth, j = 0, self.i + 1
            while j < len(self.toks):
                if self.toks[j][0] == "[":
                    depth += 1
                elif self.toks[j][0] == "]":
                    depth -= 1
                    if depth == 0:
                        break
                j += 1
            if self.toks[j + 1][0] in ("=",) + COMPOUND_ALL:
                _b, _k = self.lookup_cont_var(t[1])
                raise Rt2Sa3Error(
                    CONT_PREFIX[_k] + "IndexWriteUnsupported",
                    t[2],
                    f"{t[1]}[..] write; use insert(..)")
        if t[0] == "ID" and self.peek(1)[0] == "." and \
                self.peek(2)[0] == "ID" and \
                self.peek(2)[1] == "clear" and \
                self.peek(3)[0] == "(" and \
                self.lookup_cont_var(t[1])[0] and \
                self.lookup_cont_var(t[1])[1] in (
                    "hashmap", "hashset", "btreemap",
                    "btreestr", "vecdeque"):
            base, _k = self.lookup_cont_var(t[1])
            self.check_cont_mut(base, t[2], "clear")
            if self.closure_stack and \
                    self.scope_index(t[1]) < \
                    self.closure_stack[-1]["scope_depth"]:
                raise Rt2Sa3Error(
                    "ClosureCaptureUnsupported", t[2],
                    f"{t[1]}: {CONT_PREFIX[_k]} capture not "
                    "modelled")
            self.next(); self.next(); self.next()
            self.expect("("); self.expect(")")
            self.expect(";")
            lines = [f"{pad}{base}_0 = 0"]
            if _k == "btreestr":
                for i in range(BTSTR_CAP):
                    occ, _key, _v = self._btstr_slots(i)
                    lines.append(f"{pad}{base}_{occ} = 0")
            elif _k != "vecdeque":
                for i in range(CONT_CAP):
                    occ, _key, _v = self._cont_slots(i)
                    lines.append(f"{pad}{base}_{occ} = 0")
            return lines
        # batch8 fam-dyn: Vec<dyn Fn> push/clear/pop-discard
        if t[0] == "ID" and self.peek(1)[0] == "." and \
                self.peek(2)[0] == "ID" and \
                self.peek(2)[1] in ("push", "clear", "pop") and \
                self.peek(3)[0] == "(" and \
                self.lookup_dynvec(t[1]):
            base = self.lookup_dynvec(t[1])
            meth = self.peek(2)[1]
            if not self.dynvecs[base]["mut"]:
                raise Rt2Sa3Error(
                    "ImmutableAssign", t[2],
                    f"{meth} needs a let mut Vec<dyn Fn> "
                    "binding")
            if self.closure_stack and \
                    self.scope_index(t[1]) < \
                    self.closure_stack[-1]["scope_depth"]:
                raise Rt2Sa3Error(
                    "ClosureCaptureUnsupported", t[2],
                    f"{t[1]}: Vec<dyn Fn> capture not modelled")
            self.next(); self.next(); self.next()
            self.expect("(")
            pre = []
            if meth == "push":
                info = self.closure_arg(t[2], t[1], pre)
                self.expect(")")
                self.expect(";")
                self.dynvec_push_lines(pre, base, info, t[2])
                return [pad + l for l in pre]
            self.expect(")")
            self.expect(";")
            if meth == "clear":
                return [f"{pad}{base}_0 = 0"]
            # pop discard: len decrements when non-empty; the
            # popped closure value does not escape
            pre.append(f"if {base}_0 > 0 {{")
            pre.append(f" {base}_0 = {base}_0 - 1")
            pre.append("}")
            return [pad + l for l in pre]
        # batch8: VecDeque push_back/push_front/insert and
        # PathBuf push unit statements; mem::swap statement
        if t[0] == "ID" and self.peek(1)[0] == "." and \
                self.peek(2)[0] == "ID" and \
                self.peek(3)[0] == "(" and \
                self.lookup_cont_var(t[1])[0] and \
                ((self.lookup_cont_var(t[1])[1] == "vecdeque"
                  and self.peek(2)[1] in ("push_back",
                                          "push_front",
                                          "insert")) or
                 (self.lookup_cont_var(t[1])[1] == "pathbuf"
                  and self.peek(2)[1] == "push")):
            base, _k = self.lookup_cont_var(t[1])
            if self.closure_stack and \
                    self.scope_index(t[1]) < \
                    self.closure_stack[-1]["scope_depth"]:
                raise Rt2Sa3Error(
                    "ClosureCaptureUnsupported", t[2],
                    f"{t[1]}: {CONT_PREFIX[_k]} capture not "
                    "modelled")
            self.next(); self.next()
            meth = self.next()
            pre = []
            if _k == "vecdeque":
                self._deque_push_lines(pre, base, meth)
            else:
                self.check_cont_mut(base, t[2], "push")
                self.expect("(")
                if self.cont_value_ahead() and \
                        self.peek()[0] == "ID" and \
                        self.lookup_cont_var(
                            self.peek()[1])[1] in ("path",
                                                   "pathbuf"):
                    _k2, slots = self.cont_value_slots(
                        pre, t[2], "PathBuf::push")
                    argbase = self.materialize_agg(
                        pre, _k2, slots)
                else:
                    argbase = self.parse_string_expr(
                        pre, "str", t[2], "PathBuf::push")
                self.accept(",")
                self.expect(")")
                self._path_push_lines(pre, base, argbase, t[2])
            self.expect(";")
            return [pad + l for l in pre]
        if (t[0] == "ID" and self._mem_path_ahead() == "swap") or \
                (t[0] == "ID" and t[1] == "swap" and
                 "swap" in self.mem_imports and
                 self.lookup_local("swap") is None and
                 self.peek(1)[0] == "("):
            pre = []
            self._mem_call(pre, stmt=True)
            self.expect(";")
            return [pad + l for l in pre]
        # batch5: Vec mutating method statements push/clear/pop
        if t[0] == "ID" and self.peek(1)[0] == "." and \
                self.peek(2)[0] == "ID" and \
                self.peek(2)[1] in ("push", "clear", "pop") and \
                self.peek(3)[0] == "(" and \
                self.lookup_vec_var(t[1]) and \
                not self.lookup_cont_var(t[1])[0]:
            base = self.lookup_vec_var(t[1])
            meth = self.peek(2)[1]
            self.check_vec_mut(base, t[2], meth)
            if self.closure_stack and \
                    self.scope_index(t[1]) < \
                    self.closure_stack[-1]["scope_depth"]:
                raise Rt2Sa3Error(
                    "ClosureCaptureUnsupported", t[2],
                    f"{t[1]}: Vec capture not modelled")
            self.next(); self.next()
            self.next()  # name . meth
            self.expect("(")
            pre = []
            if meth == "push":
                e = self.expr(pre)
                self.check_scalar_text(e, t[2])
                self.expect(")")
                self.expect(";")
                val = self.fresh()
                pre.append(f"let {val} = ({e}) + 0")
                self.trap_if(pre, f"{base}_0 >= {VEC_CAP}")
                for i in range(VEC_CAP):
                    pre.append(f"if {base}_0 == {i} {{")
                    pre.append(f" {base}_{i + 1} = {val} + 0")
                    pre.append("}")
                pre.append(f"{base}_0 = {base}_0 + 1")
                return [pad + l for l in pre]
            self.expect(")")
            self.expect(";")
            if meth == "clear":
                return [f"{pad}{base}_0 = 0"]
            # pop statement: discard the Option, keep the effect
            self.i -= 6  # rewind name . pop ( ) ; for vec_pop_slots
            slots = self.vec_pop_slots(pre)
            self.expect(";")
            return [pad + l for l in pre]
        # batch6 deref write: *r op= e / (*r) op= e
        if (t[0] == "*" and self.peek(1)[0] == "ID" and
                self.peek(2)[0] in ("=",) + COMPOUND_ALL) or \
                (t[0] == "(" and
                           self.peek(1)[0] == "*" and
                           self.peek(2)[0] == "ID" and
                           self.peek(3)[0] == ")" and
                           self.peek(4)[0] in
                           ("=",) + COMPOUND_ALL):
            paren = t[0] == "("
            if paren:
                self.next()
            self.next()  # *
            name_tok = self.expect("ID")
            if paren:
                self.expect(")")
            op = self.next()[0]
            marker, info = self.lookup_ref(name_tok[1])
            if info is None:
                raise Rt2Sa3Error(
                    "DerefUnsupported", t[2],
                    f"*{name_tok[1]} is not a reference")
            self.ref_usable(name_tok[1], marker, info, t[2])
            if info["kind"] in ("refstruct", "refmutstruct"):
                raise Rt2Sa3Error(
                    "BorrowValueUnsupported", t[2],
                    f"*{name_tok[1]} = struct value; write "
                    f"{name_tok[1]}.field")
            if not info["mut_borrow"]:
                raise Rt2Sa3Error(
                    "BorrowMutateUnsupported", t[2],
                    f"*{name_tok[1]} writes through a shared "
                    "reference")
            pre = []
            e = self.expr(pre)
            self.check_scalar(e, t[2], "deref assign")
            self.expect(";")
            lines = self.scalar_write_lines(
                pre, info["target"], e, op, t[2])
            return [pad + l for l in pre] + \
                [pad + l for l in lines]
        # batch3 component writes: t.0 op= e / a[idx] op= e /
        # self.field op= e (impl value-self local copies)
        if t[0] == "ID" and t[1] == "self" and self.self_info \
                and self.peek(1)[0] == "." and self.peek(2)[0] == "ID" \
                and self.peek(3)[0] in ("=",) + COMPOUND_ALL:
            sname, skind, fields = self.self_info
            if skind == "ref":
                raise Rt2Sa3Error("BorrowMutateUnsupported",
                                  t[2],
                                  "&self method writes self field")
            self.next(); self.next()
            field = self.next()
            op = self.next()[0]
            if field[1] not in fields:
                raise Rt2Sa3Error("StructUnknownField", field[2],
                                  f"{sname}.{field[1]}")
            pre = []
            e = self.expr(pre)
            self.check_scalar(e, field[2], "struct field")
            self.expect(";")
            lines = self.scalar_write_lines(
                pre, ("selffield", field[1]), e, op, field[2])
            return [pad + l for l in pre] + \
                [pad + l for l in lines]
        if t[0] == "ID" and self.peek(1)[0] == "." and \
                self.peek(2)[0] == "INT" and \
                self.peek(3)[0] in ("=",) + COMPOUND_ALL:
            base, kind, n = self.lookup_agg(t[1])
            if kind != "tuple":
                raise Rt2Sa3Error("TupleIndexUnsupported", t[2], t[1])
            self.next(); self.next()
            it = self.next()
            op = self.next()[0]
            i = int(it[1])
            if i >= n:
                raise Rt2Sa3Error("TupleIndexOutOfBounds", it[2],
                                  f"{i} >= {n}")
            if not self.agg_mut.get(base, False):
                raise Rt2Sa3Error("ImmutableAssign", t[2], t[1])
            pre = []
            e = self.expr(pre)
            self.check_scalar(e, t[2], "tuple element")
            self.expect(";")
            target = f"{base}_{i}"
            if op in COMPOUND_EXPAND:
                return [pad + l for l in pre] + \
                    [f"{pad}{target} = {target} "
                     f"{COMPOUND_EXPAND[op]} ({e})"]
            return [pad + l for l in pre] + \
                [f"{pad}{target} {op} ({e}) + 0" if op == "="
                 else f"{pad}{target} {op} {e}"]
        if t[0] == "ID" and self.peek(1)[0] == "[" and \
                self.lookup_agg(t[1])[1] == "array":
            # a[idx] op= e ; scan for the matching ] then op
            depth, j = 0, self.i + 1
            while j < len(self.toks):
                if self.toks[j][0] == "[": depth += 1
                elif self.toks[j][0] == "]":
                    depth -= 1
                    if depth == 0: break
                j += 1
            if self.toks[j + 1][0] in ("=",) + COMPOUND_ALL:
                base, kind, n = self.lookup_agg(t[1])
                if not self.agg_mut.get(base, False):
                    raise Rt2Sa3Error("ImmutableAssign", t[2], t[1])
                self.next(); self.next()  # name [
                idx_pre = []
                idx = self.expr(idx_pre)
                self.expect("]")
                op = self.next()[0]
                pre = []
                e = self.expr(pre)
                self.check_scalar(e, t[2], "array element")
                self.check_scalar(idx, t[2], "index")
                self.expect(";")
                lines = [pad + l for l in idx_pre]
                if re.fullmatch(r"\d+", idx.strip()):
                    i = int(idx.strip())
                    if i >= n:
                        raise Rt2Sa3Error("ArrayIndexOutOfBounds",
                                          t[2], f"{i} >= {n}")
                    lines += [pad + l for l in pre]
                    target = f"{base}_{i}"
                    if op in COMPOUND_EXPAND:
                        lines.append(f"{pad}{target} = {target} "
                                     f"{COMPOUND_EXPAND[op]} ({e})")
                    elif op == "=":
                        lines.append(f"{pad}{target} = ({e}) + 0")
                    else:
                        lines.append(f"{pad}{target} {op} {e}")
                    return lines
                idxv = idx
                if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", idxv):
                    idxv = self.fresh()
                    lines.append(f"{pad}let {idxv} = {idx}")
                lines += [pad + l for l in pre]
                val = e
                if op != "=":
                    cur = self.array_select(pre, base, n, idxv, t[2])
                    # array_select appended to pre after lines built;
                    # rebuild: its lines belong before the store
                    lines = [pad + l for l in idx_pre]
                    if idxv != idx:
                        lines.append(f"{pad}let {idxv} = {idx}")
                    lines += [pad + l for l in pre]
                    bop = COMPOUND_EXPAND.get(op, op[:-1])
                    val = f"({cur}) {bop} ({e})"
                valv = self.fresh()
                lines.append(f"{pad}let {valv} = {val}")
                ok = self.fresh_flag()
                lines.append(f"{pad}let mut {ok} = 0")
                for i in range(n):
                    lines.append(f"{pad}if {idxv} == {i} {{")
                    lines.append(f"{pad} {base}_{i} = {valv} + 0")
                    lines.append(f"{pad} {ok} = 1")
                    lines.append(f"{pad}}}")
                trap = self.fresh()
                lines.append(f"{pad}if {ok} == 0 {{")
                lines.append(f"{pad} let {trap} = 1 / 0")
                lines.append(f"{pad}}}")
                return lines
        # field write / compound field write. sa3 takes only
        # `p.x = <simple operand>`; a compound field write or an
        # expression RHS would pass through verbatim as invalid SA,
        # so both are lowered here. Mutability is NOT checked here:
        # sa3 raises ImmutableAssign for an immutable receiver.
        if t[0] == "ID" and self.peek(1)[0] == "." and \
           self.peek(2)[0] == "ID" and \
           self.peek(3)[0] in ("=",) + COMPOUND_ALL:
            recv = self.next()
            self.next()  # .
            field = self.next()
            op = self.next()[0]
            rmarker, rinfo = self.lookup_ref(recv[1])
            if rinfo is not None:
                if rinfo["kind"] not in ("refstruct",
                                         "refmutstruct"):
                    raise Rt2Sa3Error(
                        "StructFieldOnScalar", field[2],
                        recv[1])
                self.ref_usable(recv[1], rmarker, rinfo,
                                recv[2])
                if not rinfo["mut_borrow"]:
                    raise Rt2Sa3Error(
                        "BorrowMutateUnsupported", field[2],
                        f"{recv[1]}.{field[1]} writes through "
                        "a shared reference")
                sname = rinfo["sname"]
                if field[1] not in [x for x, _ in
                                    self.structs[sname]]:
                    raise Rt2Sa3Error(
                        "StructUnknownField", field[2],
                        f"{sname}.{field[1]}")
                pre = []
                e = self.expr(pre)
                self.check_scalar(e, field[2], "struct field")
                self.expect(";")
                lines = self.struct_field_write_lines(
                    pre, rinfo["target"], sname, field[1], e,
                    op, field[2])
                return [pad + l for l in pre] + \
                    [pad + l for l in lines]
            self.check_field(recv[1], field[1], field[2])
            self.check_no_live_borrow(
                self.root_of(recv[1]), field[2],
                f"{recv[1]}.{field[1]}")
            emitted = self.lookup_local(recv[1]) or recv[1]
            pre = []
            e = self.expr(pre)
            self.check_scalar(e, field[2], "struct field")
            self.expect(";")
            if self.ty_of(e) is not None:
                raise Rt2Sa3Error("StructFieldTypeMismatch", field[2],
                                  f"{recv[1]}.{field[1]} is i64-class")
            lines = [pad + l for l in pre]
            if op == "=":
                if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", e):
                    tmp = self.fresh()
                    lines.append(f"{pad}let {tmp} = {e}")
                    e = tmp
                lines.append(f"{pad}{emitted}.{field[1]} = {e}")
            else:
                tmp = self.fresh()
                lines.append(f"{pad}let mut {tmp} = {emitted}.{field[1]}")
                if op in COMPOUND_EXPAND:
                    lines.append(f"{pad}{tmp} = {tmp} "
                                 f"{COMPOUND_EXPAND[op]} ({e})")
                else:
                    lines.append(f"{pad}{tmp} {op} {e}")
                lines.append(f"{pad}{emitted}.{field[1]} = {tmp}")
            return lines
        # assignment / compound / expression statement / tail expr
        if t[0] == "ID" and self.peek(1)[0] == "::" and \
                self.peek(2)[0] == "ID" and \
                self.peek(3)[0] in ("=",) + COMPOUND_ALL:
            raise Rt2Sa3Error("EnumVariantAssign", t[2],
                              f"{t[1]}::{self.peek(2)[1]}")
        if t[0] == "ID" and self.peek(1)[0] in ("=",) + COMPOUND_ALL:
            name_tok = self.next()
            name = name_tok[1]
            op = self.next()[0]
            self.check_for_scope(name, t[2])
            local = self.lookup_local(name)
            if self.lookup_kind(name) == "for_immut":
                raise Rt2Sa3Error("ForVarImmutableAssign", t[2],
                                  f"{name} is an immutable for variable; "
                                  f"use `for mut {name}` to reassign the copy")
            if local is None and name in self.variant_of:
                raise Rt2Sa3Error("EnumVariantAssign", t[2], name)
            if local is None and name in self.enums:
                raise Rt2Sa3Error("EnumTypeAssign", t[2], name)
            found, vty = self.lookup_var(name)
            if local is not None and local in self.refs:
                if op != "=":
                    raise Rt2Sa3Error(
                        "BorrowMutateUnsupported", t[2],
                        f"{name} {op}: compound assign on a "
                        "reference binding")
                return self.borrow_assign_lines(
                    pad, name, t[2], local, self.refs[local])
            self.check_no_live_borrow(self.root_of(name), t[2],
                                      name)
            if self.closure_stack and \
                    self.scope_index(name) >= 0 and \
                    self.scope_index(name) < \
                    self.closure_stack[-1]["scope_depth"]:
                raise Rt2Sa3Error(
                    "ClosureCaptureMutateUnsupported", t[2],
                    f"{name}: captured by copy, no write-back")
            sbase, skind = self.lookup_string(name)
            if sbase is not None:
                if op == "=":
                    pre = []
                    src = self.parse_string_expr(
                        pre, skind, name_tok[2], name)
                    self.expect(";")
                    return self.agg_store_lines(
                        pad, sbase, pre, self.string_slots(src),
                        name_tok[2])
                if op == "+=":
                    if skind != "String":
                        raise Rt2Sa3Error(
                            "StringMutateUnsupported", t[2],
                            f"+= on {skind}")
                    if not self.agg_mut.get(sbase, False):
                        raise Rt2Sa3Error("ImmutableAssign", t[2],
                                          name)
                    pre = []
                    src = self.parse_string_expr(
                        pre, "str", name_tok[2], name)
                    self.expect(";")
                    self.append_string(pre, sbase, src,
                                       name_tok[2])
                    return [pad + l for l in pre]
                raise Rt2Sa3Error("StringOpUnsupported", t[2], op)
            if op == "=" and (self.peek()[0] in ("|", "||") or
                              (self.at_kw("move") and
                               self.peek(1)[0] in ("|", "||"))):
                raise Rt2Sa3Error("ClosureAssignUnsupported", t[2],
                                  name)
            # batch5: aggregate assignment (literal/ctor/var/
            # aggregate-return call/if/match/loop value)
            _pb, _pe, _pn = self.lookup_payload_var(name)
            _ab, _ak, _an = self.lookup_agg(name)
            _cb, _ck2 = self.lookup_cont_var(name)
            target_kind = ("payload", _pe) if _pb is not None else \
                ("struct", vty) if vty is not None else \
                ("slice", "i64") if self.lookup_slice_var(name) else \
                (_ck2, "i64") if _cb is not None else \
                ("vec", "i64") if self.lookup_vec_var(name) else \
                (self.lookup_nested_var(name)[1], "i64") \
                if self.lookup_nested_var(name)[0] else \
                (_ak, _an) if _ak is not None else None
            ahead = self.agg_call_ahead()
            if op == "=" and (target_kind is not None or
                              (ahead is not None and
                               self.toks[ahead[1]][0] == ";")):
                if target_kind is None:
                    raise Rt2Sa3Error(
                        "VecTypeMismatch"
                        if ahead is not None and
                        ahead[0][0] == "vec"
                        else CONT_PREFIX[ahead[0][0]] +
                        "TypeMismatch"
                        if ahead is not None and
                        ahead[0][0] in CONT_PREFIX
                        else "AggTypeMismatch",
                        t[2],
                        f"{name} is not an aggregate binding")
                pre = []
                _kind, slots = self.agg_value_elems(
                    pre, target_kind, name_tok[2], name)
                self.expect(";")
                return self.agg_store_value(
                    pad, name, local, name_tok[2], target_kind,
                    pre, slots)
            if op == "=" and \
                    self.lookup_payload_var(name)[0] is not None:
                base, ename, _n = self.lookup_payload_var(name)
                pre = []
                _en, slots = self.payload_value_elems(
                    pre, ename, name_tok[2], name)
                self.expect(";")
                return self.agg_store_lines(pad, base, pre, slots,
                                            name_tok[2])
            if _ck2 == "duration" and op in ("+=", "-=", "*=",
                                             "/="):
                pre = []
                self._duration_compound(pre, _cb, op, t[2])
                self.expect(";")
                return [pad + l for l in pre]
            if self.lookup_vec_var(name) and _cb is None:
                raise Rt2Sa3Error(
                    "SliceValueUnsupported"
                    if self.lookup_slice_var(name)
                    else "VecValueUnsupported", t[2],
                    f"{name} {op}: compound assign on a "
                    f"{'slice' if self.lookup_slice_var(name) else 'Vec'}")
            if self.lookup_nested_var(name)[0]:
                raise Rt2Sa3Error(
                    "NestedValueUnsupported", t[2],
                    f"{name} {op}: compound assign on a nested "
                    "container")
            if op == "=" and \
                    self.nested_value_terminator() == ";":
                raise Rt2Sa3Error(
                    "NestedTypeMismatch", t[2],
                    f"{name} is not a nested-container binding")
            if _cb is not None:
                raise Rt2Sa3Error(
                    CONT_PREFIX[_ck2] + "ValueUnsupported", t[2],
                    f"{name} {op}: compound assign on a "
                    f"{CONT_PREFIX[_ck2]}")
            if op == "=" and \
                    self.vec_value_terminator() == ";":
                raise Rt2Sa3Error("VecTypeMismatch", t[2],
                                  f"{name} is not a Vec binding")
            if op == "=":
                for _ck in CONT_PREFIX:
                    if self.cont_value_terminator(_ck) == ";":
                        raise Rt2Sa3Error(
                            CONT_PREFIX[_ck] + "TypeMismatch",
                            t[2],
                            f"{name} is not a "
                            f"{CONT_PREFIX[_ck]} binding")
            if op == "=" and \
                    self.slice_value_terminator() == ";":
                raise Rt2Sa3Error("SliceTypeMismatch", t[2],
                                  f"{name} is not a &[i64] binding")
            if op == "=" and self.ctor_ahead() is not None:
                raise Rt2Sa3Error("PayloadTypeMismatch", t[2],
                                  f"{name} is not a payload "
                                  "binding")
            if op == "=" and vty is not None and \
                    self.peek()[0] == "ID" and \
                    self.peek(1)[0] == ";" and \
                    self.lookup_var(self.peek()[1])[1] is not None:
                # q = p; field-wise stores (by-value copy)
                pre = []
                elems = self.struct_arg_elems(pre, vty, t[2], name)
                self.expect(";")
                given = {f: v for (f, _), v in
                         zip(self.structs[vty], elems)}
                return self.struct_field_stores(
                    pad, pre, local or name, vty, given)
            if op == "=" and self.at_kw("loop"):
                if vty is not None:
                    raise Rt2Sa3Error("StructTypeMismatch", t[2], name)
                lines, result, _ = self.loop_lines(indent, demand_value=True)
                self.expect(";")
                return lines + [f"{pad}{local or name} = ({result} + 0)"]
            pre = []
            if op == "=" and self.lookup_agg(name)[1] is not None:
                base, kind, n = self.lookup_agg(name)
                if self.peek()[0] in ("(", "[") and \
                        self.agg_literal_ahead():
                    elems = self.agg_elems(pre, kind, name_tok[2])
                    self.expect(";")
                    if len(elems) != n:
                        raise Rt2Sa3Error("AggTypeMismatch",
                                          name_tok[2], name)
                    return self.agg_store_lines(pad, base, pre,
                                                elems, name_tok[2])
                if self.peek()[0] == "ID" and \
                        self.peek(1)[0] == ";" and \
                        self.lookup_agg(self.peek()[1])[1] == kind:
                    src = self.next()
                    self.expect(";")
                    sbase, _, sn = self.lookup_agg(src[1])
                    if sn != n:
                        raise Rt2Sa3Error("AggTypeMismatch",
                                          name_tok[2], name)
                    return self.agg_store_lines(
                        pad, base, pre,
                        [f"{sbase}_{i}" for i in range(n)],
                        name_tok[2])
                raise Rt2Sa3Error("AggTypeMismatch", name_tok[2],
                                  f"{name} is {kind} {n}")
            if op == "=" and self.at_struct_literal():
                sname, lit, given = self.parse_struct_literal(pre)
                self.expect(";")
                if found and vty != sname:
                    raise Rt2Sa3Error("StructTypeMismatch", name_tok[2],
                                      name)
                if found:
                    return self.struct_field_stores(
                        pad, pre, local or name, sname, given)
                self.env_stack[-1][name] = sname
                if self.scopes:
                    self.scopes[-1][name] = name
                return [pad + l for l in pre] + [f"{pad}{name} = {lit}"]
            e = self.expr(pre)
            self.check_scalar(e, name_tok[2], name)
            self.expect(";")
            target_w = self.float_texts.get(local) \
                if local is not None else None
            if target_w is not None or \
                    self.float_of(e) is not None:
                if target_w is None:
                    raise Rt2Sa3Error(
                        "FloatTypeMismatch", name_tok[2],
                        f"{name}: float assigned to an integer "
                        "binding")
                if op == "=":
                    core = self.coerce_float(
                        pre, e, target_w, name_tok[2], name)
                    return [pad + l for l in pre] + \
                        [f"{pad}{local} = {core}"]
                bop = COMPOUND_EXPAND.get(op, op[:-1])
                result = self.float_binop(pre, bop, local, e,
                                          name_tok[2])
                return [pad + l for l in pre] + \
                    [f"{pad}{local} = {result}"]
            ety = self.ty_of(e)
            if op != "=" and (ety is not None or vty is not None):
                raise Rt2Sa3Error("StructValueInExprUnsupported",
                                  name_tok[2], op)
            if op == "=" and ety is not None:
                # parenthesised literal temp assigned to an existing
                # struct binding: field-wise stores (rebinding the
                # stack struct is SA RegisterRedefinition); to a fresh
                # name: rename the temp def, no copy.
                m = re.fullmatch(r"\(*(__rt_t\d+)\)*", e.strip())
                core = m.group(1) if m else None
                if core and self.temp_ty.get(core) == ety and pre and \
                   pre[-1].startswith(f"let {core} = {ety} {{"):
                    if found and vty != ety:
                        raise Rt2Sa3Error("StructTypeMismatch",
                                          name_tok[2], name)
                    if found:
                        return self.struct_field_stores(
                            pad, pre, local or name, ety,
                            self.temp_given.get(core, {}))
                    pre[-1] = f"{name} = " + pre[-1][len(core) + 7:]
                    self.env_stack[-1][name] = ety
                    self.env_stack[-1][name] = ety
                    if self.scopes:
                        self.scopes[-1][name] = name
                    return [pad + l for l in pre]
                raise Rt2Sa3Error("StructCopyUnsupported", name_tok[2], e)
            if op == "=" and found and vty is not None:
                raise Rt2Sa3Error("StructTypeMismatch", name_tok[2], name)
            if self.agg_kind_of_text(e) is not None:
                raise Rt2Sa3Error("AggTypeMismatch", name_tok[2],
                                  f"{name}: aggregate value "
                                  "assigned as scalar")
            if op == "=" and not found:
                self.env_stack[-1][name] = None
            if op in COMPOUND_EXPAND:
                return [pad + l for l in pre] + \
                    [f"{pad}{local or name} = {local or name} "
                     f"{COMPOUND_EXPAND[op]} ({e})"]
            return [pad + l for l in pre] + \
                   [f"{pad}{local or name} {op} {e}"]
        # batch5: aggregate tail value / discarded aggregate
        # call or Vec value statement
        rctx = self.current_ret_ctx()
        arm_kind = self.arm_tail.get("kind") \
            if self.arm_tail is not None else None
        want_kind = arm_kind if self.arm_tail is not None else \
            rctx["kind"] if rctx is not None else None
        ahead = self.agg_call_ahead()
        vec_form = self.vec_value_terminator() in (";", "}")
        cont_form = self.cont_value_terminator() in (";", "}")
        slice_form = self.slice_value_terminator() in (";", "}")
        nested_form = self.nested_value_terminator(
            want_kind) in (";", "}")
        if (ahead is not None and
                self.toks[ahead[1]][0] in (";", "}")) or \
                (want_kind is not None and
                 self.agg_form_ahead(want_kind)) or vec_form or \
                cont_form or slice_form or nested_form:
            discard = (ahead is not None and
                       self.toks[ahead[1]][0] == ";") or \
                (vec_form and want_kind != ("vec", "i64")
                 and not nested_form) or \
                (nested_form and (want_kind is None or
                                  want_kind[0]
                                  not in NESTED_KINDS)) or \
                (cont_form and (want_kind is None or
                                want_kind[0] not in CONT_PREFIX)) or \
                (slice_form and want_kind != ("slice", "i64"))
            pre = []
            kind, slots = self.agg_value_elems(
                pre, None if discard else want_kind, t[2], "tail")
            if self.accept(";"):
                return [pad + l for l in pre]
            if self.peek()[0] != "}":
                raise Rt2Sa3Error("ExpectedSemicolon",
                                  self.peek()[2])
            if arm_kind is not None:
                self.arm_tail["has_value"] = True
                return [pad + l for l in pre] + \
                    self.agg_assign_slots_lines(
                        pad, self.arm_tail["result"], slots)
            if self.arm_tail is not None and kind[0] == "vec":
                raise Rt2Sa3Error("VecValueUnsupported", t[2],
                                  "Vec match-arm value")
            if self.arm_tail is not None and \
                    kind[0] in NESTED_KINDS:
                raise Rt2Sa3Error(
                    "NestedValueUnsupported", t[2],
                    "nested container match-arm value")
            if self.arm_tail is not None and \
                    kind[0] in CONT_PREFIX:
                raise Rt2Sa3Error(
                    CONT_PREFIX[kind[0]] + "ValueUnsupported",
                    t[2],
                    f"{CONT_PREFIX[kind[0]]} match-arm value")
            if kind != want_kind:
                raise Rt2Sa3Error(
                    self.agg_return_reject_name(kind),
                    t[2], self.agg_kind_name(kind))
            if want_kind is None:
                raise Rt2Sa3Error(
                    self.agg_return_reject_name(kind),
                    t[2], self.agg_kind_name(kind))
            return self.agg_return_lines(pad, pre, slots, rctx)
        # batch5 fam-try remainder: payload ctor/var/call as a
        # discarded statement (`Some(1);` / `o;`) or as fn tail
        # in a scalar fn (loud PayloadReturnUnsupported); the
        # aggregate tail/discard forms above already claimed
        # aggregate-return calls and agg-kind tails.
        term = self.payload_value_start()
        if term == ";" or (term == "}" and self.arm_tail is None):
            pre = []
            _en, slots = self.payload_value_elems(
                pre, self.cur_ret if term == "}" else None,
                t[2], "tail" if term == "}" else "discard")
            if term == ";":
                self.expect(";")
                return [pad + l for l in pre]
            if self.cur_ret is None:
                raise Rt2Sa3Error(
                    "PayloadReturnUnsupported", t[2],
                    "payload tail value in a scalar fn")
            return self.payload_ret_lines(pad, pre, slots)
        pre = []
        e = self.expr(pre)
        if self.accept(";"):
            if self.agg_kind_of_text(e) is not None:
                return [pad + l for l in pre]
            return [pad + l for l in pre] + \
                   ([f"{pad}let {self.fresh()} = {e}"] if e.startswith("__rt_t") is False else [])
        # tail expression: only valid as block-final, caller checks }
        if self.peek()[0] != "}":
            raise Rt2Sa3Error("ExpectedSemicolon", self.peek()[2])
        ak = self.agg_kind_of_text(e)
        if ak is not None:
            if ak[0] == "string" and self.arm_tail is not None \
                    and arm_kind is None:
                raise Rt2Sa3Error(
                    "StringMatchUnsupported", t[2],
                    "match arm string value not modelled")
            raise Rt2Sa3Error(
                self.agg_return_reject_name(ak), t[2], e)
        if arm_kind is not None:
            raise Rt2Sa3Error("AggTypeMismatch", t[2],
                              "scalar tail in aggregate match arm")
        if self.arm_tail is not None:
            if self.float_of(e) is not None:
                raise Rt2Sa3Error(
                    "FloatValueUnsupported", t[2],
                    "match arm float value not modelled")
            self.arm_tail["has_value"] = True
            return [pad + l for l in pre] + \
                   [f"{pad}{self.arm_tail['result']} = ({e}) + 0"]
        if want_kind is not None:
            raise Rt2Sa3Error(
                "VecReturnUnsupported"
                if want_kind[0] == "vec"
                else "NestedReturnUnsupported"
                if want_kind[0] in NESTED_KINDS
                else CONT_PREFIX[want_kind[0]] +
                "ReturnUnsupported"
                if want_kind[0] in CONT_PREFIX
                else "ReturnTypeMismatch",
                t[2],
                f"scalar tail in "
                f"{self.agg_kind_name(want_kind)}-returning fn")
        return self.ret_lines(pad, pre, e)

    def loop_lines(self, indent, demand_value=False, agg_kind=None):
        """loop { ... } -> let mut result = 0; while 1 { ... }.
        break expr assigns result first (break_stmt). Mixed bare and
        value breaks are a Rust type error: loud, never defaulted.
        demand_value (let/assign/return) also rejects bare-only;
        no break at all is diverging and allowed (result unreachable).
        agg_kind: result is a list of slot temps, break aggregate
        values assign every slot."""
        pad = " " * indent
        t = self.next()  # loop
        if agg_kind is not None:
            result = [self.fresh()
                      for _ in range(self.agg_slot_count(agg_kind))]
        else:
            result = self.fresh()
        ctx = {"kind": "loop", "result": result,
               "agg_kind": agg_kind,
               "bare_break": False, "value_break": False}
        self.ctx.append(ctx)
        body = self.block(indent + 1)
        self.ctx.pop()
        if ctx["bare_break"] and ctx["value_break"]:
            raise Rt2Sa3Error("BreakValueMismatch", t[2],
                              "loop breaks both with and without a value")
        if demand_value and ctx["bare_break"] and not ctx["value_break"]:
            raise Rt2Sa3Error("LoopExprNoValue", t[2],
                              "loop used as a value breaks without one")
        if agg_kind is not None:
            lines = [f"{pad}let mut {r} = 0" for r in result]
        else:
            lines = [f"{pad}let mut {result} = 0"]
        lines += [f"{pad}while 1 == 1 {{"] + body + [f"{pad}}}"]
        return lines, result, ctx

    def break_stmt(self, indent):
        pad = " " * indent
        t = self.next()  # break
        loop = self._innermost_loop()
        if loop is None:
            # still consume nothing: loud reject at break token
            raise Rt2Sa3Error("BreakOutsideLoop", t[2])
        if self.accept(";"):
            return self.break_lines(indent, t[2])
        if loop["kind"] != "loop":
            raise Rt2Sa3Error("BreakValueUnsupported", t[2],
                              "break with a value only exits loop, "
                              f"not {loop['kind']}")
        pre = []
        if loop.get("agg_kind") is not None:
            _kind, slots = self.agg_value_elems(
                pre, loop["agg_kind"], t[2], "break")
            self.expect(";")
            loop["value_break"] = True
            value_lines = [pad + l for l in pre] + \
                self.agg_assign_slots_lines(
                    pad, loop["result"], slots)
            return self.break_lines(indent, t[2],
                                    value_lines=value_lines)
        e = self.expr(pre)
        self.check_scalar(e, t[2], "break value")
        if self.float_of(e) is not None:
            raise Rt2Sa3Error(
                "FloatValueUnsupported", t[2],
                "loop break float value not modelled")
        self.expect(";")
        self.reject_agg_scalar(e, t[2], "break")
        loop["value_break"] = True
        value_lines = self.assign_lines(pad, loop["result"], pre, e)
        return self.break_lines(indent, t[2], value_lines=value_lines)

    def for_stmt(self, indent):
        """for [mut] i in a..b / a..=b { body } lowered to a while over
        a fresh counter: bounds bind once before the loop, the user
        variable is a fresh per-iteration copy (immutable unless
        `for mut`, whose writes hit only the copy), and continue
        emits the increment first (see stmt). Inclusive ranges use
        a done flag instead of counter+1 past the end, so
        a..=MAX does not overflow. a >= b (a > b inclusive) is
        empty, matching Rust ranges; there is no descending form.
        Arrays, iterators and method chains are loud rejects."""
        pad = " " * indent
        t = self.next()  # for
        mut = bool(self.accept("ID", "mut"))
        pt = self.peek()
        pat = None  # batch6: [(name, mut), (name, mut)] tuple pat
        if pt[0] == "(":
            self.next()
            pat = []
            while self.peek()[0] != ")":
                pmut = mut or bool(self.accept("ID", "mut"))
                if self.peek()[0] in ("(", "[", "&") or \
                        self.at_kw("ref"):
                    raise Rt2Sa3Error(
                        "ForPatternUnsupported", self.peek()[2],
                        "only plain [mut] name / _ in a "
                        "(k, v) pattern")
                ptok = self.expect("ID")
                if ptok[1] in REJECT_KW or ptok[1] in (
                        "in", "loop", "for", "while", "if", "else",
                        "let", "match", "mut", "fn", "return",
                        "break", "continue", "const", "true",
                        "false") or (pmut and ptok[1] == "_"):
                    raise Rt2Sa3Error("ForPatternUnsupported",
                                      ptok[2], ptok[1])
                if ptok[1] in self.fns:
                    raise Rt2Sa3Error(
                        "ForVarShadowsFnUnsupported", ptok[2],
                        ptok[1])
                pat.append((ptok[1], pmut))
                if not self.accept(","):
                    break
                if self.peek()[0] == ")":
                    break
            self.expect(")")
            if len(pat) != 2:
                raise Rt2Sa3Error(
                    "ForPatternUnsupported", pt[2],
                    "(k, v) pattern needs exactly 2 names")
            name = None
        else:
            if pt[0] in ("&", "[") or self.at_kw("ref"):
                raise Rt2Sa3Error(
                    "ForPatternUnsupported", pt[2],
                    "only `for [mut] name` / `for _` / "
                    "`for (k, v)` patterns")
            name_tok = self.expect("ID")
            name = name_tok[1]
            if name in REJECT_KW or name in (
                    "in", "loop", "for", "while", "if", "else",
                    "let", "match", "mut", "fn", "return", "break",
                    "continue", "const", "true", "false") or \
                    (mut and name == "_"):
                raise Rt2Sa3Error("ForPatternUnsupported",
                                  name_tok[2], name)
            if name in self.fns:
                raise Rt2Sa3Error("ForVarShadowsFnUnsupported",
                                  name_tok[2], name)
        if not self.accept("ID", "in"):
            raise Rt2Sa3Error("ForHeaderUnsupported", self.peek()[2],
                              "expected `in`")
        # batch5: for b in s.bytes() / "lit".bytes(), and
        # for x in v / vec![..] / Vec::new() / make() (snapshot
        # copy, so body mutation of the source Vec cannot change
        # the iteration; Rust consumes it, the source stays
        # usable here, a stated prototype residual).
        bytes_base = None
        bytes_head = []
        if self.peek()[0] == "ID" and \
                self.lookup_string(self.peek()[1])[0] and \
                self.peek(1)[0] == "." and \
                self.peek(2)[0] == "ID" and \
                self.peek(2)[1] in ("bytes", "as_bytes") and \
                self.peek(3)[0] == "(" and \
                self.peek(4)[0] == ")":
            bytes_base = self.lookup_string(self.next()[1])[0]
            self.next(); self.next(); self.next(); self.next()
        elif self.peek()[0] in ("STR", "BSTR") and \
                self.peek(1)[0] == "." and \
                self.peek(2)[0] == "ID" and \
                self.peek(2)[1] in ("bytes", "as_bytes") and \
                self.peek(3)[0] == "(" and \
                self.peek(4)[0] == ")":
            pre = []
            bytes_base = self.literal_string(pre, self.next())
            self.next(); self.next(); self.next(); self.next()
            bytes_head = [pad + l for l in pre]
        if bytes_base is None and self._str_ahead_at(self.i):
            # scan for a top-level .bytes()/.as_bytes() before {
            depth, j, found = 0, self.i, False
            while j < len(self.toks):
                tk = self.toks[j]
                if tk[0] == "(":
                    depth += 1
                elif tk[0] == ")":
                    depth -= 1
                elif depth == 0 and tk[0] in ("{", ";", "EOF"):
                    break
                elif depth == 0 and tk[0] == "." and \
                        self.toks[j+1][0] == "ID" and \
                        self.toks[j+1][1] in ("bytes",
                                               "as_bytes") and \
                        self.toks[j+2][0] == "(" and \
                        self.toks[j+3][0] == ")":
                    found = True
                    break
                j += 1
            if found:
                pre = []
                self.stop_at_bytes = True
                try:
                    bytes_base = self.parse_string_expr(
                        pre, None, t[2], "for iterable")
                finally:
                    self.stop_at_bytes = False
                self.expect(".")
                self.expect("ID")  # bytes / as_bytes
                self.expect("("); self.expect(")")
                bytes_head = [pad + l for l in pre]
        if bytes_base is None:
            _nf = self.nested_for(indent, pad, t, name, mut, pat)
            if _nf is not None:
                return _nf
        vec_base = None
        vec_end = None
        # batch6: for x in &v / &a / &v[lo..hi] / v.iter() /
        # a.iter() / s.iter() / into_iter forms -- same snapshot
        # copy as for x in v. map/filter in a for header stays
        # ForIteratorUnsupported below (no terminal to eat it).
        iter_for = bytes_base is None and (
            self.slice_value_terminator() == "{" or
            (self.peek()[0] == "ID" and
             self._slice_src(self.peek()[1]) is not None and
             self.peek(1)[0] == "." and
             self.peek(2)[0] == "ID" and
             self.peek(2)[1] in ("iter", "into_iter") and
             self.peek(3)[0] == "(" and self.peek(4)[0] == ")" and
             self.peek(5)[0] == "{"))
        if bytes_base is None and (iter_for or
                self.vec_value_ahead() or
                (self.peek()[0] == "ID" and
                 self.lookup_vec_var(self.peek()[1]) and
                 self.peek(1)[0] == "{")):
            pre = []
            if iter_for and self.slice_value_ahead():
                slots = self.slice_value_slots(pre, t[2], "for")
            elif iter_for:
                recv = self.next()
                self.next(); self.next()  # . iter
                self.expect("("); self.expect(")")
                slots = self._slice_whole_slots(recv[1], recv[2])
            else:
                slots = self.vec_value_slots(pre, t[2], "for")
            if self.peek()[0] == ".":
                raise Rt2Sa3Error("ForIteratorUnsupported",
                                  self.peek()[2],
                                  "method chain on a Vec")
            vec_base = self.fresh().replace("__rt_t", "__rt_u")
            self.vecs[vec_base] = VEC_CAP
            self.agg_mut[vec_base] = False
            bytes_head = [pad + l for l in pre] + \
                [f"{pad}let {vec_base}_{i} = ({s}) + 0"
                 for i, s in enumerate(slots)]
            vec_end = self.fresh()
            bytes_head.append(f"{pad}let {vec_end} = {vec_base}_0 + 0")
        # batch6: for (k, v) in m / &m / m.iter() and
        # for x in s / &s / s.iter() (snapshot copy, slot order;
        # body mutation of the source cannot change iteration,
        # and the source stays usable -- stated residuals, as
        # with Vec for). Occupied slots only run the body.
        cont_candidate = False
        _save = self.i
        if self.peek()[0] == "&":
            self.i += 1
        if self.cont_value_ahead() or (
                self.peek()[0] == "ID" and
                self.lookup_cont_var(self.peek()[1])[0] and
                self.peek(1)[0] == "." and
                self.peek(2)[0] == "ID" and
                self.peek(2)[1] == "iter" and
                self.peek(3)[0] == "("):
            cont_candidate = True
        self.i = _save
        if cont_candidate:
            self.accept("&")  # &m / &s flat snapshot, & erased
            pre = []
            if self.peek()[0] == "ID" and \
                    self.lookup_cont_var(self.peek()[1])[0] and \
                    self.peek(1)[0] == ".":
                src = self.next()
                base0, ckind = self.lookup_cont_var(src[1])
                if self.closure_stack and \
                        self.scope_index(src[1]) < \
                        self.closure_stack[-1]["scope_depth"]:
                    raise Rt2Sa3Error(
                        "ClosureCaptureUnsupported", src[2],
                        f"{src[1]}: {CONT_PREFIX[ckind]} "
                        "capture not modelled")
                self.next()  # .
                meth = self.expect("ID")
                if meth[1] != "iter":
                    raise Rt2Sa3Error(
                        "ForIteratorUnsupported", meth[2],
                        f"{CONT_PREFIX[ckind]}.{meth[1]}() "
                        "iterable; only .iter()")
                self.expect("("); self.expect(")")
                slots = [f"{base0}_{i}"
                         for i in range(STD_SLOTS[ckind])]
            else:
                _kind, slots = self.cont_value_slots(
                    pre, t[2], "for")
                ckind = _kind[0]
                if self.peek()[0] == ".":
                    self.next()
                    meth = self.expect("ID")
                    if meth[1] != "iter":
                        raise Rt2Sa3Error(
                            "ForIteratorUnsupported", meth[2],
                            f"{CONT_PREFIX[ckind]}.{meth[1]}() "
                            "iterable; only .iter()")
                    self.expect("("); self.expect(")")
            if ckind in ("btreestr", "duration", "path",
                         "pathbuf"):
                raise Rt2Sa3Error(
                    "ForIteratorUnsupported", t[2],
                    f"{CONT_PREFIX[ckind]} iteration not "
                    "modelled" +
                    (" (String-key bindings); use "
                     "get/contains_key" if ckind == "btreestr"
                     else ""))
            if ckind in ("hashmap", "btreemap") and \
                    pat is None and name != "_":
                raise Rt2Sa3Error(
                    "ForPatternUnsupported", t[2],
                    f"{CONT_PREFIX[ckind]} iteration yields "
                    "(k, v); use `for (k, v) in m`")
            if ckind in ("hashset", "vecdeque") and \
                    pat is not None:
                raise Rt2Sa3Error(
                    "ForPatternUnsupported", t[2],
                    f"{CONT_PREFIX[ckind]} iteration yields "
                    "one value; use `for x in s`")
            snap = self.fresh().replace("__rt_t", "__rt_u")
            self.conts[snap] = ckind
            self.agg_mut[snap] = False
            head = [pad + l for l in pre] + \
                [f"{pad}let {snap}_{i} = ({v}) + 0"
                 for i, v in enumerate(slots)]
            counter = self.fresh()
            occv, kv, vv = (self.fresh(), self.fresh(),
                            self.fresh())
            head.append(f"{pad}let mut {counter} = 0")
            head.append(f"{pad}let mut {occv} = 0")
            head.append(f"{pad}let mut {kv} = 0")
            head.append(f"{pad}let mut {vv} = 0")

            def inc_cont(ind, counter=counter):
                return [" " * ind + f"{counter} += 1"]

            binds = []
            if pat is not None:
                binds = [(pat[0][0], pat[0][1], kv),
                         (pat[1][0], pat[1][1], vv)]
            elif name != "_":
                binds = [(name, mut, kv)]
            seed = {}
            bind_vals = []
            for bname, bmut, srcv in binds:
                if bname == "_":
                    continue
                bval = self.fresh()
                bind_vals.append((bname, bmut, bval, srcv))
                seed[bname] = (bval, "for_mut" if bmut
                               else "for_immut")
            self.ctx.append({"kind": "for", "inc": inc_cont})
            body = self.block(indent + 1, seed=seed)
            self.ctx.pop()
            for bname, _bm, _bv, _sv in bind_vals:
                self.expired_for.add(bname)
            if ckind == "vecdeque":
                lines = head + \
                    [f"{pad}while {counter} < {snap}_0 {{"]
                sel_pre = []
                sel = self.vec_select(sel_pre, snap, counter,
                                      t[2])
                lines += [pad + " " + l for l in sel_pre]
                lines.append(f"{pad} {kv} = {sel}")
                for bname, bmut, bval, srcv in bind_vals:
                    kw = "let mut" if bmut else "let"
                    lines.append(
                        f"{pad} {kw} {bval} = {srcv} + 0")
                lines += [" " + l if l.strip() else l
                          for l in body]
                lines += inc_cont(indent + 1)
                lines.append(f"{pad}}}")
                return lines
            lines = head + \
                [f"{pad}while {counter} < {CONT_CAP} {{"]
            for i in range(CONT_CAP):
                occ, key, vslot = self._cont_slots(i)
                lines.append(f"{pad} if {counter} == {i} {{")
                lines.append(f"{pad}  {occv} = {snap}_{occ} + 0")
                lines.append(f"{pad}  {kv} = {snap}_{key} + 0")
                lines.append(f"{pad}  {vv} = {snap}_{vslot} + 0")
                lines.append(f"{pad} }}")
            lines.append(f"{pad} if {occv} != 0 {{")
            for bname, bmut, bval, srcv in bind_vals:
                kw = "let mut" if bmut else "let"
                lines.append(f"{pad}  {kw} {bval} = {srcv} + 0")
            # body lines are indented for indent+1; nest one
            # more level inside the occupied check
            lines += [" " + l if l.strip() else l for l in body]
            lines.append(f"{pad} }}")
            lines += inc_cont(indent + 1)
            lines.append(f"{pad}}}")
            return lines
        if pat is not None:
            raise Rt2Sa3Error(
                "ForPatternUnsupported", t[2],
                "(k, v) pattern only over a HashMap")
        if bytes_base is not None or vec_base is not None:
            counter = self.fresh()
            val = self.fresh() if name != "_" else None
            head = bytes_head + [f"{pad}let mut {counter} = 0"]

            def inc_it(ind, counter=counter):
                return [" " * ind + f"{counter} += 1"]

            seed = {}
            if name != "_":
                seed[name] = (val, "for_mut" if mut
                              else "for_immut")
            self.ctx.append({"kind": "for", "inc": inc_it})
            body = self.block(indent + 1, seed=seed)
            self.ctx.pop()
            if name != "_":
                self.expired_for.add(name)
            iter_len = vec_end if vec_base is not None else \
                f"{bytes_base}_0"
            lines = head + \
                [f"{pad}while {counter} < {iter_len} {{"]
            if name != "_":
                kw = "let mut" if mut else "let"
                sel_pre = []
                if vec_base is not None:
                    sel = self.vec_select(sel_pre, vec_base,
                                          counter, t[2])
                else:
                    sel = self.select_byte(sel_pre, bytes_base,
                                           counter)
                lines += [pad + " " + l for l in sel_pre]
                lines.append(f"{pad} {kw} {val} = ({sel} + 0)")
            lines += body
            last = body[-1] if body else ""
            if not (last.startswith(" " * (indent + 1)) and
                    not last[indent + 1:indent + 2].isspace() and
                    last.strip().split(" ")[0] in
                    ("break", "continue", "return")):
                lines += inc_it(indent + 1)
            lines.append(f"{pad}}}")
            return lines
        # batch3: for x in arr / for x in [..] -- index loop over
        # flattened components, per-iteration copy like ranges.
        # batch5: for x in array-returning call too.
        ahead = self.agg_call_ahead()
        if (self.peek()[0] == "ID" and
                self.lookup_agg(self.peek()[1])[1] == "array" and
                self.peek(1)[0] == "{") or \
                (self.peek()[0] == "[" and self.agg_literal_ahead()) or \
                (ahead is not None and ahead[0][0] == "array" and
                 self.toks[ahead[1]][0] == "{"):
            pre = []
            if ahead is not None and ahead[0][0] == "array" and \
                    self.toks[ahead[1]][0] == "{":
                _kind, elems = self.agg_value_elems(
                    pre, ahead[0], t[2], "for")
                base = self.fresh().replace("__rt_t", "__rt_u")
                self.arrays[base] = len(elems)
                self.agg_mut[base] = False
                head = [pad + l for l in pre] + \
                    [f"{pad}let {base}_{i} = ({e}) + 0"
                     for i, e in enumerate(elems)]
                n = len(elems)
            elif self.peek()[0] == "[":
                elems = self.agg_elems(pre, "array", t[2])
                base = self.fresh().replace("__rt_t", "__rt_u")
                self.arrays[base] = len(elems)
                self.agg_mut[base] = False
                head = [pad + l for l in pre] + \
                    [f"{pad}let {base}_{i} = ({e}) + 0"
                     for i, e in enumerate(elems)]
                n = len(elems)
            else:
                src = self.next()
                base, _, n = self.lookup_agg(src[1])
                head = []
            counter = self.fresh()
            val = self.fresh() if name != "_" else None
            head.append(f"{pad}let mut {counter} = 0")

            def inc(ind, counter=counter):
                return [" " * ind + f"{counter} += 1"]

            seed = {}
            if name != "_":
                seed[name] = (val, "for_mut" if mut else "for_immut")
            self.ctx.append({"kind": "for", "inc": inc})
            body = self.block(indent + 1, seed=seed)
            self.ctx.pop()
            if name != "_":
                self.expired_for.add(name)
            lines = head + [f"{pad}while {counter} < {n} {{"]
            if name != "_":
                kw = "let mut" if mut else "let"
                sel_pre = []
                sel = self.array_select(sel_pre, base, n, counter,
                                        t[2])
                lines += [pad + " " + l for l in sel_pre]
                lines.append(f"{pad} {kw} {val} = {sel}")
            lines += body
            last = body[-1] if body else ""
            if not (last.startswith(" " * (indent + 1)) and
                    not last[indent + 1:indent + 2].isspace() and
                    last.strip().split(" ")[0] in
                    ("break", "continue", "return")):
                lines += inc(indent + 1)
            lines.append(f"{pad}}}")
            return lines
        # classify the iterable before parsing: a top-level `..`
        # before the body brace is a range; `(a..b)` alone is too;
        # anything else (array/var/call/method chain) is an iterator
        if self.peek()[0] == "[":
            raise Rt2Sa3Error("ForArrayUnsupported", self.peek()[2],
                              "for over an array literal")
        depth, top_range, j = 0, False, self.i
        while j < len(self.toks):
            tok = self.toks[j]
            if tok[0] in ("(", "["):
                depth += 1
            elif tok[0] in (")", "]"):
                depth -= 1
            elif depth == 0 and tok[0] in ("{", ";", "EOF"):
                break
            elif depth == 0 and tok[0] in ("..", "..="):
                top_range = True
                break
            j += 1
        paren_range = False
        if self.peek()[0] == "(":
            depth, inner_range, k = 0, False, self.i
            while k < len(self.toks):
                tok = self.toks[k]
                if tok[0] == "(":
                    depth += 1
                elif tok[0] == ")":
                    depth -= 1
                    if depth == 0:
                        break
                elif depth == 1 and tok[0] in ("..", "..="):
                    inner_range = True
                k += 1
            paren_range = inner_range and k + 1 < len(self.toks) and \
                self.toks[k + 1][0] == "{"
        if not top_range and not paren_range:
            raise Rt2Sa3Error("ForIteratorUnsupported", self.peek()[2],
                              "only a..b / a..=b ranges; arrays, "
                              "iterators and method chains unsupported")
        if paren_range:
            self.next()  # (
        if self.peek()[0] in ("..", "..="):
            raise Rt2Sa3Error("ForRangeMissingBoundUnsupported",
                              self.peek()[2], "range needs a start bound")
        pre_s = []
        start_e = self.expr(pre_s, stop_range=True)
        self.reject_agg_scalar(start_e, t[2], "for")
        if self.peek()[0] not in ("..", "..="):
            raise Rt2Sa3Error("ForIteratorUnsupported", self.peek()[2])
        inclusive = self.next()[0] == "..="
        if self.peek()[0] in ("{", ")"):
            raise Rt2Sa3Error("ForRangeMissingBoundUnsupported",
                              self.peek()[2], "range needs an end bound")
        pre_e = []
        end_e = self.expr(pre_e)
        self.reject_agg_scalar(end_e, t[2], "for")
        if paren_range:
            self.expect(")")
        if self.peek()[0] == ".":
            raise Rt2Sa3Error("ForIteratorUnsupported", self.peek()[2],
                              "method chain on a range (rev/step_by/...)")
        counter, endv = self.fresh(), self.fresh()
        done = self.fresh() if inclusive else None
        val = self.fresh() if name != "_" else None
        lines = self.bind_lines(pad, "let mut", counter, pre_s, start_e)
        lines += self.bind_lines(pad, "let", endv, pre_e, end_e)
        if inclusive:
            lines.append(f"{pad}let mut {done} = 0")
            cond = f"({done} == 0) & ({counter} <= {endv})"
        else:
            cond = f"{counter} < {endv}"

        def inc(ind, counter=counter, endv=endv, done=done,
                inclusive=inclusive):
            p = " " * ind
            if not inclusive:
                return [f"{p}{counter} += 1"]
            return [f"{p}if {counter} == {endv} {{",
                    f"{p} {done} = 1",
                    f"{p}}} else {{",
                    f"{p} {counter} += 1",
                    f"{p}}}"]

        seed = {}
        if name != "_":
            seed[name] = (val, "for_mut" if mut else "for_immut")
        self.ctx.append({"kind": "for", "inc": inc})
        body = self.block(indent + 1, seed=seed)
        self.ctx.pop()
        if name != "_":
            self.expired_for.add(name)
        lines.append(f"{pad}while {cond} {{")
        if name != "_":
            kw = "let mut" if mut else "let"
            lines.append(f"{pad} {kw} {val} = {counter}")
        lines += body
        # fallthrough increment, unless the body ends in an
        # unconditional break/continue/return at body level
        # (continue already emitted its increment; the rest exit)
        last = body[-1] if body else ""
        if not (last.startswith(" " * (indent + 1)) and
                not last[indent + 1:indent + 2].isspace() and
                last.strip().split(" ")[0] in
                ("break", "continue", "return")):
            lines += inc(indent + 1)
        lines.append(f"{pad}}}")
        return lines

    def ret_lines(self, pad, pre, e, agg=False):
        if e.strip().strip("()") in self.refs:
            raise Rt2Sa3Error(
                "BorrowReturnUnsupported", self.peek()[2],
                "reference tail return is frozen")
        if self.cur_ret is not None and not agg:
            # scalar return/tail value in an Option/Result fn
            # would leave the caller's out buffer unwritten
            raise Rt2Sa3Error(
                "PayloadTypeMismatch", self.peek()[2],
                f"scalar value returned from a fn returning "
                f"{self.cur_ret}")
        rctx = self.current_ret_ctx()
        float_ret = rctx.get("float") if rctx else None
        if float_ret is not None or \
                self.float_of(e) is not None:
            if float_ret is None:
                raise Rt2Sa3Error(
                    "FloatTypeMismatch", self.peek()[2],
                    "float returned from an integer fn")
            core = self.coerce_float(pre, e, float_ret,
                                     self.peek()[2], "return")
            return [pad + l for l in pre] + \
                [f"{pad}return {core}"]
        lines = [pad + l for l in pre]
        if e in self.variant_of:
            # sa3 return passes its operand verbatim; bare variant
            # would reach SA unresolved, so return the literal.
            lines.append(f"{pad}return {self.variant_of[e][1]}")
        elif re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", e):
            lines.append(f"{pad}return {e}")
        else:
            tmp = self.fresh()
            lines.append(f"{pad}let {tmp} = {e}")
            lines.append(f"{pad}return {tmp}")
        return lines

    def if_expr_into(self, lines, tmp):
        """Parse `cond { arm } else ...` (`if` consumed), append sa3
        lines assigning the arm value to tmp. Arm calls hoist into
        their own branch, so an untaken arm never runs. Returns
        True when every path diverges (return/break/continue) and
        tmp is never assigned."""
        cond_pre = []
        cond = self.expr(cond_pre)
        self.reject_agg_cond(cond, self.peek()[2])
        lines += cond_pre
        then_lines, then_val = self.arm_block()
        if then_val is not None and \
                self.float_of(then_val) is not None:
            raise Rt2Sa3Error(
                "FloatValueUnsupported", self.peek()[2],
                "if-expression float arm not modelled; use a "
                "float variable and assign in branches")
        if then_val is not None and self.is_string_text(then_val):
            raise Rt2Sa3Error(
                "StringIfExprUnsupported", self.peek()[2],
                "if-expression string arm not modelled")
        if not self.at_kw("else"):
            raise Rt2Sa3Error("IfExprMissingElse", self.peek()[2])
        self.next()
        lines.append(f"if ({cond}) != 0 {{")
        lines += then_lines
        if then_val is not None:
            lines.append(f"{tmp} = ({then_val}) + 0")
        lines.append("} else {")
        if self.at_kw("if"):
            self.next()
            else_div = self.if_expr_into(lines, tmp)
        else:
            else_lines, else_val = self.arm_block()
            if else_val is not None and \
                    self.float_of(else_val) is not None:
                raise Rt2Sa3Error(
                    "FloatValueUnsupported", self.peek()[2],
                    "if-expression float arm not modelled")
            if else_val is not None and \
                    self.is_string_text(else_val):
                raise Rt2Sa3Error(
                    "StringIfExprUnsupported", self.peek()[2],
                    "if-expression string arm not modelled")
            lines += else_lines
            if else_val is not None:
                lines.append(f"{tmp} = ({else_val}) + 0")
            else_div = else_val is None
        lines.append("}")
        return then_val is None and else_div

    def agg_if_value(self, pre, want, line, what):
        """if/else aggregate value: slot result temps assigned
        in each arm (arm calls stay inside their branch)."""
        result = [self.fresh()
                  for _ in range(self.agg_slot_count(want))]
        lines = [f"let mut {r} = 0" for r in result]
        if self.agg_if_into(lines, result, want):
            raise Rt2Sa3Error("IfExprBothArmsDivergeUnsupported",
                              line, what)
        pre += lines
        return want, result

    def agg_if_into(self, lines, result, want):
        """Parse `if cond {..} else ..` (`if` at cursor),
        append lines assigning result slots; True if every
        path diverges."""
        self.expect("ID")  # if
        cond_pre = []
        self.no_struct_lit = True
        cond = self.expr(cond_pre)
        self.no_struct_lit = False
        self.reject_agg_cond(cond, self.peek()[2])
        then_lines, then_slots = self.arm_block(want)
        if not self.at_kw("else"):
            raise Rt2Sa3Error("IfExprMissingElse", self.peek()[2])
        self.next()
        lines += cond_pre
        lines.append(f"if ({cond}) != 0 {{")
        lines += then_lines
        if then_slots is not None:
            lines += self.agg_assign_slots_lines(
                "", result, then_slots)
        lines.append("} else {")
        if self.at_kw("if"):
            else_div = self.agg_if_into(lines, result, want)
        else:
            else_lines, else_slots = self.arm_block(want)
            lines += else_lines
            if else_slots is not None:
                lines += self.agg_assign_slots_lines(
                    "", result, else_slots)
            else_div = else_slots is None
        lines.append("}")
        return then_slots is None and else_div

    def arm_block(self, kind=None):
        """Parse `{ stmts; tail }` of an if-expression arm.
        Returns (sa3 lines, tail value or None if the arm
        diverges via return/break/continue). Tail value is an
        expr text (scalar kind None) or slot texts (agg kind)."""
        self.expect("{")
        lines = []
        while True:
            t = self.peek()
            if t[0] == "}":
                raise Rt2Sa3Error("IfExprArmNoValue", t[2])
            if t[0] == "EOF":
                raise Rt2Sa3Error("UnterminatedBlock", t[2])
            if self.at_kw("if"):
                # tail if-expression, or statement if: try the
                # expression form, fall back to statement form
                # when it has no else / no arm value.
                save = self.i
                pre = []
                try:
                    if kind is not None:
                        _k, val = self.agg_value_elems(
                            pre, kind, t[2], "if arm")
                    else:
                        val = self.expr(pre)
                        self.reject_agg_scalar(val, t[2], "if arm")
                except Rt2Sa3Error as err:
                    if err.name not in ("IfExprMissingElse",
                                        "IfExprArmNoValue"):
                        raise
                    self.i = save
                    lines += self.stmt(1)
                    continue
                if self.accept(";"):
                    lines += pre
                    if kind is None and not val.startswith("__rt_t"):
                        lines.append(f"let {self.fresh()} = {val}")
                    continue
                if self.peek()[0] != "}":
                    raise Rt2Sa3Error("ExpectedSemicolon",
                                      self.peek()[2])
                self.next()
                return lines + pre, val
            if self.at_kw("match") or self.at_kw("loop"):
                if self.at_kw("match"):
                    mlines, val, arms = self.parse_match(
                        1, agg_kind=kind)
                    self.check_match_value(arms)
                else:
                    mlines, val, _ctx = self.loop_lines(
                        1, demand_value=True, agg_kind=kind)
                if self.accept(";"):
                    lines += mlines
                    continue
                if self.peek()[0] != "}":
                    raise Rt2Sa3Error("ExpectedSemicolon",
                                      self.peek()[2])
                self.next()
                if kind is None:
                    return lines + mlines, f"({val} + 0)"
                return lines + mlines, val
            if t[0] == "ID" and (t[1] in ("let", "const", "while",
                                           "for", "return", "break",
                                           "continue")
                                 or t[1] in REJECT_KW) or \
               (t[0] == "ID" and self.peek(1)[0] in
                    ("=",) + COMPOUND_ALL):
                lines += self.stmt(1)
                if t[1] in ("return", "break", "continue") and \
                   self.peek()[0] == "}":
                    self.next()
                    return lines, None
                continue
            if kind is not None and self.agg_form_ahead(kind):
                pre = []
                _k, slots = self.agg_value_elems(
                    pre, kind, t[2], "if arm")
                if self.accept(";"):
                    lines += pre
                    continue
                if self.peek()[0] != "}":
                    raise Rt2Sa3Error("ExpectedSemicolon",
                                      self.peek()[2])
                self.next()
                return lines + pre, slots
            pre = []
            e = self.expr(pre)
            if self.accept(";"):
                lines += pre
                if self.agg_kind_of_text(e) is None and \
                        not e.startswith("__rt_t"):
                    lines.append(f"let {self.fresh()} = {e}")
                continue
            if self.peek()[0] != "}":
                raise Rt2Sa3Error("ExpectedSemicolon", self.peek()[2])
            self.next()
            if kind is not None:
                raise Rt2Sa3Error("AggTypeMismatch", t[2],
                                  "scalar tail in aggregate "
                                  "if arm")
            if not self.is_string_text(e):
                self.reject_agg_scalar(e, t[2], "if arm")
            # string tail returns as marker text; if_expr_into
            # rejects it as StringIfExprUnsupported
            return lines + pre, e
    # ---------- match (batch2 fam4) ----------
    def check_match_value(self, arms):
        for a in arms:
            for pending in a.get("pending", []):
                self.check_match_value(pending)
            if not a["has_value"] and not a["terminates"]:
                raise Rt2Sa3Error(
                    "MatchArmNoValueUnsupported", a["line"],
                    "arm block has no tail value and does not "
                    "return/break/continue; add a tail expression")

    def _innermost_loop(self):
        for c in reversed(self.ctx):
            if c["kind"] in ("while", "loop", "for"):
                return c
        return None

    def break_lines(self, indent, line, value_lines=None, loop_ctx=None):
        """Bare break (value_lines None) or value break already
        assigned to loop result. Through a match: set its flag and
        break the match; post-match check breaks the loop."""
        pad = " " * indent
        lines = list(value_lines or [])
        for idx in range(len(self.ctx) - 1, -1, -1):
            c = self.ctx[idx]
            if c["kind"] in ("while", "loop", "for"):
                if value_lines is None and c["kind"] == "loop":
                    c["bare_break"] = True
                return lines + [f"{pad}break"]
            if c["kind"] == "match":
                if any(x["kind"] in ("while", "loop", "for")
                       for x in self.ctx[:idx]):
                    return lines + [f"{pad}{c['flag']} = 1",
                                    f"{pad}break"]
                raise Rt2Sa3Error(
                    "BreakOutsideLoop", line,
                    "break in match with no enclosing loop")
        raise Rt2Sa3Error("BreakOutsideLoop", line)

    def continue_lines(self, indent, line):
        pad = " " * indent
        loop = self._innermost_loop()
        if loop is None:
            raise Rt2Sa3Error("ContinueOutsideLoop", line)
        if loop["kind"] == "for":
            return loop["inc"](indent) + [f"{pad}continue"]
        return [f"{pad}continue"]

    def _pat_range_check(self):
        t = self.peek()
        if t[0] in ("..", "..="):
            raise Rt2Sa3Error("MatchRangeUnsupported", t[2], t[0])

    def pattern_atom(self):
        self._pat_binds = []
        self._pat_variant = None
        pat = self._pattern_atom()
        return pat + (list(self._pat_binds),
                      self._pat_variant)

    def _payload_pat_binds(self, ename, var, line):
        self._pat_variant = var
        """Parse `(pats)` / `{fields}` after a payload variant
        pattern; fill self._pat_binds [(name, mut, slot_index)]."""
        scrut = self.match_scrut
        if scrut is not None and scrut[0] == "payload" and \
                scrut[1] == "IoResult" and ename == "Result" \
                and var in ("Ok", "Err"):
            # batch8 fam-fs: Ok/Err patterns on an io::Result
            # scrutinee (bare Ok is registered to Result)
            ename = "IoResult"
        tag, arity, fields = self.variant_info(ename, var)
        if scrut is None or scrut[0] != "payload":
            raise Rt2Sa3Error("MatchPayloadUnsupported", line,
                              f"{var}(...) on non-payload "
                              "scrutinee")
        if scrut[1] != ename:
            raise Rt2Sa3Error("MatchPayloadTypeMismatch", line,
                              f"{ename}::{var} vs {scrut[1]}")
        binds = []
        if fields is not None:
            if self.peek()[0] != "{":
                raise Rt2Sa3Error("MatchPayloadUnsupported", line,
                                  f"{ename}::{var} needs {{..}}")
            self.next()
            seen = set()
            while self.peek()[0] != "}":
                if self.peek()[0] == "..":
                    self.next()
                    if not self.accept(","): break
                    continue
                f = self.expect("ID")
                if f[1] not in fields:
                    raise Rt2Sa3Error("StructUnknownField", f[2],
                                      f"{ename}::{var}.{f[1]}")
                if f[1] in seen:
                    raise Rt2Sa3Error("MatchDuplicateField", f[2],
                                      f[1])
                seen.add(f[1])
                bname, bmut = f[1], False
                if self.accept(":"):
                    bmut = bool(self.accept("ID", "mut"))
                    bt = self.expect("ID")
                    bname = bt[1]
                    if bname != "_":
                        self._check_bind_name(bt)
                if bname != "_":
                    binds.append((bname, bmut,
                                  1 + fields.index(f[1])))
                if not self.accept(","): break
            self.expect("}")
        elif arity:
            if self.peek()[0] != "(":
                raise Rt2Sa3Error("MatchPayloadUnsupported", line,
                                  f"{ename}::{var} needs (...)")
            self.next()
            idx = 0
            if self.peek()[0] != ")":
                while True:
                    bmut = bool(self.accept("ID", "mut"))
                    bt = self.peek()
                    if bt[0] != "ID":
                        raise Rt2Sa3Error(
                            "MatchPayloadLiteralUnsupported",
                            bt[2], f"{ename}::{var} payload "
                            "pattern must bind a name or _")
                    self.next()
                    if bt[1] in ("ref", "self", "Self"):
                        raise Rt2Sa3Error(
                            "MatchRefPatternUnsupported", bt[2],
                            bt[1])
                    if self.peek()[0] in ("(", "{", "@"):
                        raise Rt2Sa3Error(
                            "MatchPayloadNestedUnsupported",
                            bt[2], bt[1])
                    if bt[1] != "_":
                        self._check_bind_name(bt)
                        binds.append((bt[1], bmut, 1 + idx))
                    idx += 1
                    if not self.accept(","): break
                    if self.peek()[0] == ")": break
            self.expect(")")
            if idx != arity:
                raise Rt2Sa3Error("EnumPayloadArity", line,
                                  f"{ename}::{var} wants {arity} "
                                  f"payload patterns, got {idx}")
        else:
            if self.peek()[0] in ("(", "{"):
                raise Rt2Sa3Error("MatchPayloadUnsupported", line,
                                  f"{ename}::{var} is unit")
        self._pat_binds = binds
        return tag

    def _pattern_atom(self):
        """Return (kind, label, key, bind_name, bind_mut, is_bool).
        kind: 'case' | 'default' | 'binding'."""
        t = self.peek()
        if t[0] == "INT":
            self.next(); self._pat_range_check()
            return ("case", t[1], ("int", int(t[1])), None, False, False)
        if t[0] == "-":
            self.next()
            n = self.peek()
            if n[0] != "INT":
                raise Rt2Sa3Error("MatchNegativePatternUnsupported", t[2],
                                  "only -<int literal> patterns")
            self.next(); self._pat_range_check()
            return ("case", "-" + n[1], ("int", -int(n[1])),
                    None, False, False)
        if t[0] == "..=":
            raise Rt2Sa3Error("MatchRangeUnsupported", t[2], "..=")
        if t[0] == "..":
            nxt = self.peek(1)
            if nxt[0] in ("INT", "-") or nxt[0] == "ID":
                raise Rt2Sa3Error("MatchRangeUnsupported", t[2], "..")
            raise Rt2Sa3Error("MatchDestructureUnsupported", t[2], "..")
        if t[0] == "(":
            raise Rt2Sa3Error("MatchTuplePatternUnsupported", t[2])
        if t[0] == "[":
            raise Rt2Sa3Error("MatchSlicePatternUnsupported", t[2])
        if t[0] == "&":
            raise Rt2Sa3Error("MatchRefPatternUnsupported", t[2], "&")
        if t[0] == "@":
            raise Rt2Sa3Error("MatchAtPatternUnsupported", t[2], "@")
        if t[0] != "ID":
            raise Rt2Sa3Error("MatchPatternUnsupported", t[2], repr(t[1]))
        name = t[1]
        if name == "_":
            self.next(); self._pat_range_check()
            return ("default", "_", None, None, False, False)
        if name in ("true", "false"):
            self.next(); self._pat_range_check()
            v = 1 if name == "true" else 0
            return ("case", str(v), ("int", v), None, False, True)
        if name == "ref":
            raise Rt2Sa3Error("MatchRefPatternUnsupported", t[2], "ref")
        if name == "mut":
            self.next()
            b = self.peek()
            if b[0] != "ID" or b[1] == "_":
                raise Rt2Sa3Error("MatchPatternUnsupported", t[2],
                                  "mut must bind a name")
            self.next()
            self._check_bind_name(b)
            if self.peek()[0] == "@":
                raise Rt2Sa3Error("MatchAtPatternUnsupported", t[2], "@")
            self._pat_range_check()
            return ("binding", None, None, b[1], True, False)
        if name in REJECT_KW or name in (
                "let", "fn", "if", "else", "while", "return", "break",
                "continue", "const", "match"):
            raise Rt2Sa3Error("MatchPatternUnsupported", t[2], name)
        ovar = self._ordering_path_ahead()
        if ovar is not None:
            if ovar not in ORDERING_VALS:
                raise Rt2Sa3Error("EnumVariantUnknown", t[2],
                                  f"Ordering::{ovar}")
            while True:
                seg = self.next()
                if seg[1] == ovar:
                    break
                self.expect("::")
            self._pat_range_check()
            return ("case", str(ORDERING_VALS[ovar]),
                    ("int", ORDERING_VALS[ovar]), None, False,
                    False)
        self.next()
        if name in ("std", "io", "fs", "ErrorKind") and \
                self.peek()[0] == "::" and \
                self.lookup_local(name) is None and \
                name not in self.enums:
            # batch8 fam-fs: ErrorKind::<Kind> pattern is its
            # kind code; fs/io patterns loud
            save_i = self.i
            segs = [name]
            while self.peek()[0] == "::" and \
                    self.peek(1)[0] == "ID":
                self.next()
                segs.append(self.next()[1])
            if segs[:-1] in (["std", "io", "ErrorKind"],
                             ["io", "ErrorKind"],
                             ["ErrorKind"]) and len(segs) >= 2:
                kname = segs[-1]
                if kname not in IO_ERROR_KINDS:
                    raise Rt2Sa3Error(
                        "IoErrorKindUnknown", t[2],
                        "ErrorKind::" + kname)
                self._pat_range_check()
                code = IO_ERROR_KINDS[kname]
                return ("case", str(code), ("int", code),
                        None, False, False)
            if segs[:2] == ["std", "fs"] or \
                    segs[:1] == ["fs"]:
                raise Rt2Sa3Error(
                    "FsUnsupported", t[2],
                    "::".join(segs) + ": no real file IO "
                    "in SA run")
            if segs[:2] == ["std", "io"] or \
                    segs[:1] == ["io"]:
                raise Rt2Sa3Error(
                    "IoUnsupported", t[2],
                    "::".join(segs) + " pattern not modelled")
            self.i = save_i
        if self.peek()[0] == "::":
            self.next()
            v = self.peek()
            if v[0] != "ID" or v[1] == "_":
                raise Rt2Sa3Error("MatchPatternUnsupported", t[2],
                                  name + "::")
            self.next()
            if self.peek()[0] == "::":
                raise Rt2Sa3Error("MatchPathUnsupported", t[2],
                                  "only Enum::Variant patterns")
            if name in self.builtins:
                if self.variant_info(name, v[1]) is None:
                    raise Rt2Sa3Error("EnumVariantUnknown", v[2],
                                      f"{name}::{v[1]}")
                tag = self._payload_pat_binds(name, v[1], t[2])
                if self.peek()[0] == "@":
                    raise Rt2Sa3Error("MatchAtPatternUnsupported",
                                      t[2], "@")
                self._pat_range_check()
                return ("case", str(tag), ("int", tag), None,
                        False, False)
            if name not in self.enums:
                raise Rt2Sa3Error("EnumUnknown", t[2], name + "::")
            if v[1] not in self.enums[name]:
                raise Rt2Sa3Error("EnumVariantUnknown", v[2],
                                  f"{name}::{v[1]}")
            if name in self.payload_enums:
                tag = self._payload_pat_binds(name, v[1], t[2])
                if self.peek()[0] == "@":
                    raise Rt2Sa3Error("MatchAtPatternUnsupported",
                                      t[2], "@")
                self._pat_range_check()
                label = f"{name}.{v[1]}"
                return ("case", label, ("int", tag), None,
                        False, False)
            if self.peek()[0] == "(":
                raise Rt2Sa3Error("MatchPayloadUnsupported", t[2],
                                  f"{name}::{v[1]}(...)")
            if self.peek()[0] == "{":
                raise Rt2Sa3Error("MatchDestructureUnsupported", t[2],
                                  f"{name}::{v[1]} {{..}}")
            if self.peek()[0] == "@":
                raise Rt2Sa3Error("MatchAtPatternUnsupported", t[2], "@")
            self._pat_range_check()
            label = f"{name}.{v[1]}"  # sa3 enum-qualified case form
            return ("case", label,
                    ("int", self.enums[name][v[1]]), None, False, False)
        if name in self.variant_of and \
                self.lookup_local(name) is None and \
                self.is_payload_enum(self.variant_of[name][0]):
            ename = self.variant_of[name][0]
            tag = self._payload_pat_binds(ename, name, t[2])
            if self.peek()[0] == "@":
                raise Rt2Sa3Error("MatchAtPatternUnsupported",
                                  t[2], "@")
            self._pat_range_check()
            label = name if ename in self.enums else str(tag)
            return ("case", label, ("int", tag), None, False,
                    False)
        if self.peek()[0] == "(":
            raise Rt2Sa3Error("MatchPayloadUnsupported", t[2], name + "(...)")
        if self.peek()[0] == "{":
            raise Rt2Sa3Error("MatchDestructureUnsupported", t[2],
                              name + " {..}")
        if self.peek()[0] == "@":
            raise Rt2Sa3Error("MatchAtPatternUnsupported", t[2], "@")
        self._pat_range_check()
        if name in self.variant_of and \
                self.lookup_local(name) is None:
            return ("case", name,
                    ("int", self.variant_of[name][1]), None, False, False)
        if name in self.consts:
            if name in self.const_vals:
                return ("case", str(self.const_vals[name]),
                        ("int", self.const_vals[name]), None, False, False)
            emitted = self.lookup_local(name) or name
            return ("case", emitted, ("label", emitted),
                    None, False, False)
        if name[0].isupper():
            raise Rt2Sa3Error("MatchPatternUnknown", t[2], name)
        self._check_bind_name(t)
        return ("binding", None, None, name, False, False)

    def _check_bind_name(self, tok):
        if tok[1].startswith("__rt_"):
            raise Rt2Sa3Error("MatchBindingReservedUnsupported", tok[2],
                              tok[1])

    def parse_patterns(self, arm_line):
        self.accept("|")  # Rust allows a leading |
        pats = [self.pattern_atom()]
        while self.accept("|"):
            pats.append(self.pattern_atom())
        if len(pats) > 1:
            if any(p[6] for p in pats):
                raise Rt2Sa3Error("MatchOrBindingUnsupported", arm_line,
                                  "payload binding inside "
                                  "or-pattern")
            if any(p[0] == "binding" for p in pats):
                raise Rt2Sa3Error("MatchOrBindingUnsupported", arm_line,
                                  "binding inside or-pattern")
            if any(p[0] == "default" for p in pats):
                raise Rt2Sa3Error("MatchOrWildcardUnsupported", arm_line,
                                  "_ inside or-pattern")
        return pats

    def arm_body(self, indent, result, bind, scrut, agg_kind=None):
        pad = " " * (indent + 2)
        lines = []
        self.scopes.append({})
        self.binding_kinds.append({})
        self.env_stack.append({})
        try:
            return self._arm_body_inner(indent, result, bind, scrut,
                                        pad, lines, agg_kind)
        finally:
            self.env_stack.pop()
            self.binding_kinds.pop()
            self.scopes.pop()

    def _arm_body_inner(self, indent, result, bind, scrut, pad,
                        lines, agg_kind=None):
        for entry in (bind or []):
            if entry[0] == "__payload_copy":
                _k, bname, bmut, ename, sbase = entry
                kw = "let mut" if bmut else "let"
                base = self.declare_payload(bname, 0, ename, bmut)
                for i in range(self.payload_slots(ename)):
                    lines.append(
                        f"{pad}{kw} {base}_{i} = {sbase}_{i} + 0")
            else:
                bname, bmut, expr_text = entry[:3]
                kw = "let mut" if bmut else "let"
                emitted = self.declare(bname, 0, bmut)
                if len(entry) > 3 and entry[3]:
                    self.io_errors.add(emitted)
                self.env_stack[-1][bname] = None
                lines.append(
                    f"{pad}{kw} {emitted} = ({expr_text}) + 0")
        lo = self.tmp
        has_value = terminates = False
        pending = []
        if self.peek()[0] == "{":
            self.expect("{")
            info = {"result": result, "has_value": False,
                    "kind": agg_kind, "pending": []}
            saved, self.arm_tail = self.arm_tail, info
            body = []
            try:
                while self.peek()[0] != "}":
                    if self.peek()[0] == "EOF":
                        raise Rt2Sa3Error("UnterminatedBlock",
                                          self.peek()[2])
                    body += self.stmt(indent + 2)
            finally:
                self.arm_tail = saved
            self.expect("}")
            self.accept(",")
            lines += body
            has_value = info["has_value"]
            pending = info["pending"]
            last = next((l.strip() for l in reversed(body) if l.strip()),
                        "")
            terminates = last in ("break", "continue") or \
                last.startswith("return ")
        elif self.at_kw("return"):
            rt = self.next()
            rctx = self.current_ret_ctx()
            if self.peek()[0] in (",", "}"):
                if rctx is not None and rctx["kind"] is not None:
                    raise Rt2Sa3Error(
                        "PayloadReturnUnsupported"
                        if self.cur_ret is not None
                        else "StringTypeMismatch"
                        if rctx["kind"][0] == "string"
                        else "VecReturnUnsupported"
                        if rctx["kind"][0] == "vec"
                        else CONT_PREFIX[rctx["kind"][0]] +
                        "ReturnUnsupported"
                        if rctx["kind"][0] in CONT_PREFIX
                        else "ReturnTypeMismatch", rt[2],
                        "bare return in aggregate-"
                        "returning fn")
                lines.append(f"{pad}return 0")
            elif self.vec_value_terminator() in (",", "}") and \
                    (rctx is None or
                     rctx["kind"] != ("vec", "i64")):
                raise Rt2Sa3Error("VecReturnUnsupported", rt[2],
                                  "Vec return outside a "
                                  "Vec-returning fn")
            elif self.cont_value_terminator() in (",", "}") and \
                    (rctx is None or
                     rctx["kind"][0] not in CONT_PREFIX):
                _ck = next(
                    (k for k in CONT_PREFIX
                     if self.cont_value_terminator(k) in
                     (",", "}")), "hashmap")
                raise Rt2Sa3Error(
                    CONT_PREFIX[_ck] + "ReturnUnsupported",
                    rt[2],
                    f"{CONT_PREFIX[_ck]} return outside a "
                    f"{CONT_PREFIX[_ck]}-returning fn")
            elif rctx is not None and rctx["kind"] is not None:
                pre = []
                _k, slots = self.agg_value_elems(
                    pre, rctx["kind"], rt[2], "return")
                lines += self.agg_return_lines(pad, pre, slots,
                                               rctx)
            elif self.payload_value_start() in (",", "}"):
                raise Rt2Sa3Error(
                    "PayloadReturnUnsupported", rt[2],
                    "payload value returned from a scalar fn")
            else:
                pre = []
                e = self.expr(pre)
                ak = self.agg_kind_of_text(e)
                if ak is not None:
                    raise Rt2Sa3Error(
                        self.agg_return_reject_name(ak),
                        rt[2], e)
                lines += [pad + l for l in pre]
                lines += self.ret_lines(pad, [], e)
            self.accept(",")
            has_value = terminates = True
        elif self.at_kw("break") or self.at_kw("continue"):
            kw = self.next()
            if kw[1] == "continue":
                if self.peek()[0] not in (",", ";", "}"):
                    raise Rt2Sa3Error("BreakValueUnsupported", kw[2],
                                      "continue with a value / label")
                lines += self.continue_lines(indent + 2, kw[2])
            elif self.peek()[0] in (",", ";", "}"):
                lines += self.break_lines(indent + 2, kw[2])
            else:
                loop = self._innermost_loop()
                if loop is None or loop["kind"] != "loop":
                    raise Rt2Sa3Error("BreakValueUnsupported", kw[2],
                                      "break value only exits loop")
                pre = []
                loop["value_break"] = True
                if loop.get("agg_kind") is not None:
                    _k, slots = self.agg_value_elems(
                        pre, loop["agg_kind"], kw[2], "break")
                    vl = [pad + l for l in pre] + \
                        self.agg_assign_slots_lines(
                            pad, loop["result"], slots)
                else:
                    e = self.expr(pre)
                    self.reject_agg_scalar(e, kw[2], "break")
                    vl = self.assign_lines(pad, loop["result"],
                                           pre, e)
                lines += self.break_lines(indent + 2, kw[2],
                                          value_lines=vl)
            if not self.accept(","):
                self.accept(";")
            has_value = terminates = True
        elif self.peek()[0] == "ID" and \
                self.peek(1)[0] in ("=",) + COMPOUND_ALL:
            name_tok = self.next()
            name = name_tok[1]
            op = self.next()[0]
            local = self.lookup_local(name)
            if local is None and name in self.variant_of:
                raise Rt2Sa3Error("EnumVariantAssign", self.peek()[2], name)
            sbase, skind = self.lookup_string(name)
            if sbase is not None and op in ("=", "+="):
                pre = []
                if op == "=":
                    src = self.parse_string_expr(
                        pre, skind, self.peek()[2], name)
                    lines += self.agg_store_lines(
                        pad, sbase, pre,
                        self.string_slots(src), self.peek()[2])
                else:
                    if skind != "String" or \
                            not self.agg_mut.get(sbase, False):
                        raise Rt2Sa3Error(
                            "StringMutateUnsupported",
                            self.peek()[2], name)
                    src = self.parse_string_expr(
                        pre, "str", self.peek()[2], name)
                    self.append_string(pre, sbase, src,
                                       self.peek()[2])
                    lines += [pad + l for l in pre]
                if not self.accept(",") and self.peek()[0] != "}":
                    raise Rt2Sa3Error(
                        "MatchArmCommaExpected", self.peek()[2],
                        "arm expression needs a comma")
                return lines, has_value, terminates, lo, \
                    self.tmp, pending
            if sbase is not None:
                raise Rt2Sa3Error("StringOpUnsupported",
                                  self.peek()[2], op)
            _pb, _pe, _pn = self.lookup_payload_var(name)
            _ab, _ak, _an = self.lookup_agg(name)
            _vty = self.lookup_var(name)[1]
            _cb, _ck2 = self.lookup_cont_var(name)
            target_kind = ("payload", _pe) if _pb is not None else \
                ("struct", _vty) if _vty is not None else \
                ("slice", "i64") if self.lookup_slice_var(name) else \
                (_ck2, "i64") if _cb is not None else \
                ("vec", "i64") if self.lookup_vec_var(name) else \
                (self.lookup_nested_var(name)[1], "i64") \
                if self.lookup_nested_var(name)[0] else \
                (_ak, _an) if _ak is not None else None
            if _ck2 == "duration" and op in ("+=", "-=", "*=",
                                             "/="):
                pre = []
                self._duration_compound(pre, _cb, op,
                                        name_tok[2])
                lines += [pad + l for l in pre]
                if not self.accept(",") and \
                        self.peek()[0] != "}":
                    raise Rt2Sa3Error(
                        "MatchArmCommaExpected",
                        self.peek()[2],
                        "arm expression needs a comma")
                return lines, True, False, lo, self.tmp, pending
            if self.lookup_vec_var(name) and _cb is None and \
                    op != "=":
                raise Rt2Sa3Error(
                    "SliceValueUnsupported"
                    if self.lookup_slice_var(name)
                    else "VecValueUnsupported",
                    name_tok[2],
                    f"{name} {op}: compound assign on a "
                    f"{'slice' if self.lookup_slice_var(name) else 'Vec'}")
            if _cb is not None and op != "=":
                raise Rt2Sa3Error(
                    CONT_PREFIX[_ck2] + "ValueUnsupported",
                    name_tok[2],
                    f"{name} {op}: compound assign on a "
                    f"{CONT_PREFIX[_ck2]}")
            if self.lookup_nested_var(name)[0] and op != "=":
                raise Rt2Sa3Error(
                    "NestedValueUnsupported", name_tok[2],
                    f"{name} {op}: compound assign on a nested "
                    "container")
            if op == "=" and not self.lookup_vec_var(name) and \
                    not self.lookup_nested_var(name)[0] and \
                    self.vec_value_terminator() in (",", "}"):
                raise Rt2Sa3Error("VecTypeMismatch", name_tok[2],
                                  f"{name} is not a Vec binding")
            if op == "=" and \
                    not self.lookup_nested_var(name)[0] and \
                    self.nested_value_terminator() in (",", "}"):
                raise Rt2Sa3Error(
                    "NestedTypeMismatch", name_tok[2],
                    f"{name} is not a nested binding")
            if op == "=" and _cb is None:
                for _ck in CONT_PREFIX:
                    if self.cont_value_terminator(_ck) in \
                            (",", "}"):
                        raise Rt2Sa3Error(
                            CONT_PREFIX[_ck] + "TypeMismatch",
                            name_tok[2],
                            f"{name} is not a "
                            f"{CONT_PREFIX[_ck]} binding")
            if op == "=" and not self.lookup_slice_var(name) and \
                    self.slice_value_terminator() in (",", "}"):
                raise Rt2Sa3Error("SliceTypeMismatch", name_tok[2],
                                  f"{name} is not a &[i64] binding")
            pre = []
            if op == "=" and target_kind is not None:
                _k, slots = self.agg_value_elems(
                    pre, target_kind, name_tok[2], name)
                lines += self.agg_store_value(
                    pad, name, local, name_tok[2], target_kind,
                    pre, slots)
            else:
                e = self.expr(pre)
                self.reject_agg_scalar(e, self.peek()[2], op)
                lines += [pad + l for l in pre]
                if op in COMPOUND_EXPAND:
                    lines.append(f"{pad}{local or name} = {local or name} "
                                 f"{COMPOUND_EXPAND[op]} ({e})")
                else:
                    lines.append(f"{pad}{local or name} {op} {e}")
            # assignment is unit: has_value stays False, so an
            # expression match using it rejects loudly.
            if not self.accept(",") and self.peek()[0] != "}":
                raise Rt2Sa3Error("MatchArmCommaExpected",
                                  self.peek()[2],
                                  "arm expression needs a comma")
        else:
            started_block = self.at_kw("match") or \
                self.at_kw("if") or self.at_kw("loop")
            pre = []
            if agg_kind is not None and \
                    (self.agg_form_ahead(agg_kind)
                     or started_block):
                _k, slots = self.agg_value_elems(
                    pre, agg_kind, self.peek()[2], "match arm")
                lines += [pad + l for l in pre]
                lines += self.agg_assign_slots_lines(
                    pad, result, slots)
                has_value = True
            elif agg_kind is not None:
                # scalar arm in an aggregate match: only valid
                # as a discarded statement match; has_value
                # stays False so a value match rejects loudly.
                e = self.expr(pre)
                lines += [pad + l for l in pre]
                if self.agg_kind_of_text(e) is None and \
                        not e.startswith("__rt_t"):
                    lines.append(f"{pad}let {self.fresh()} = {e}")
            else:
                e = self.expr(pre)
                if self.float_of(e) is not None:
                    raise Rt2Sa3Error(
                        "FloatValueUnsupported", self.peek()[2],
                        "match arm float value not modelled; "
                        "assign a float variable in the arm")
                if self.is_string_text(e):
                    raise Rt2Sa3Error(
                        "StringMatchUnsupported", self.peek()[2],
                        "match arm string value not modelled")
                self.reject_agg_scalar(e, self.peek()[2],
                                       "match arm")
                lines += [pad + l for l in pre]
                lines.append(f"{pad}{result} = ({e}) + 0")
                has_value = True
            if not self.accept(",") and self.peek()[0] != "}" \
                    and not started_block:
                raise Rt2Sa3Error("MatchArmCommaExpected",
                                  self.peek()[2],
                                  "arm expression needs a comma")
        return lines, has_value, terminates, lo, self.tmp, pending

    def parse_match(self, indent, agg_kind=None):
        """Parse `match scrut { arms }`; return (lines, result, arms).
        Lines are indented relative to `indent`. The result temp
        (or slot temps for agg_kind) is always allocated;
        statement callers may discard it."""
        pad = " " * indent
        kw = self.expect("ID")  # match
        assert kw[1] == "match"
        self.match_count += 1
        pre = []
        saved_scrut = self.match_scrut
        scrut_base = scrut_ename = None
        if not self.pop_ahead() and \
                (self.vec_value_terminator() == "{" or
                (self.peek()[0] == "ID" and
                 self.lookup_vec_var(self.peek()[1]) and
                 not self.lookup_cont_var(self.peek()[1])[0] and
                 self.peek(1)[0] == "{")):
            raise Rt2Sa3Error(
                "SliceValueUnsupported"
                if self.peek()[0] == "ID" and
                self.lookup_slice_var(self.peek()[1])
                else "VecValueUnsupported", kw[2],
                "match on a Vec/slice value")
        if not self.cont_option_ahead() and \
                (self.cont_value_terminator() == "{" or
                (self.peek()[0] == "ID" and
                 self.lookup_cont_var(self.peek()[1])[0] and
                 self.peek(1)[0] == "{")):
            _ck = self.lookup_cont_var(self.peek()[1])[1] \
                if self.peek()[0] == "ID" else None
            if _ck is None:
                _ctor = self.cont_ctor_ahead()
                _ck = _ctor[0] if _ctor else None
            raise Rt2Sa3Error(
                (CONT_PREFIX[_ck] if _ck else "HashMap") +
                "ValueUnsupported", kw[2],
                "match on a container value")
        if self.nested_value_terminator() == "{" or \
                (self.peek()[0] == "ID" and
                 self.lookup_nested_var(self.peek()[1])[0] and
                 self.peek(1)[0] == "{"):
            raise Rt2Sa3Error(
                "NestedMatchUnsupported", kw[2],
                "match on a nested container (incl. "
                "Option<Vec<..>> Some(v) binding); use "
                "is_some/unwrap/index reads")
        ahead = self.agg_call_ahead()
        if self.ctor_ahead() is not None or \
                (ahead is not None and ahead[0][0] == "payload" and
                 self.toks[ahead[1]][0] == "{") or \
                (self.nested_elem_terminator() == "{" and
                 self.lookup_nested_var(self.peek()[1])[1]
                 == "vecopt") or \
                self.payload_value_start() == "{" or \
                (self.peek()[0] == "ID" and
                 self.lookup_payload_var(self.peek()[1])[0] and
                 self.peek(1)[0] == "{"):
            scrut_ename, slots = self.payload_value_elems(
                pre, None, kw[2], "match scrutinee")
            scrut_base = self.fresh().replace("__rt_t", "__rt_u")
            self.payloads[scrut_base] = (
                scrut_ename, self.payload_slots(scrut_ename))
            scrut_lines = pre + [
                f"let mut {scrut_base}_{i} = ({v}) + 0"
                for i, v in enumerate(slots)]
            scrut = f"{scrut_base}_0"
            self.match_scrut = ("payload", scrut_ename,
                                scrut_base)
        else:
            e = self.expr(pre)
            if self.float_of(e) is not None:
                raise Rt2Sa3Error(
                    "FloatMatchUnsupported", kw[2],
                    "match on a float scrutinee not modelled")
            ak = self.agg_kind_of_text(e)
            if ak is not None:
                raise Rt2Sa3Error(
                    "MatchStructScrutineeUnsupported"
                    if ak[0] == "struct" else
                    "StringMatchUnsupported"
                    if ak[0] == "string" else
                    "MatchAggScrutineeUnsupported", kw[2], e)
            if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*|\d+", e):
                scrut, scrut_lines = e, pre
            else:
                scrut = self.fresh()
                scrut_lines = pre + [f"let {scrut} = {e}"]
            self.match_scrut = ("scalar", None, scrut)
        self.expect("{")
        if agg_kind is not None:
            result = [self.fresh() for _ in
                      range(self.agg_slot_count(agg_kind))]
        else:
            result = self.fresh()
        flag = self.fresh_flag() \
            if any(c["kind"] in ("while", "loop", "for")
                   for c in self.ctx) else None
        self.ctx.append({"kind": "match", "flag": flag})
        arms = []
        try:
            while self.peek()[0] != "}":
                if self.peek()[0] == "EOF":
                    raise Rt2Sa3Error("UnterminatedBlock", self.peek()[2])
                arm_line = self.peek()[2]
                pats = self.parse_patterns(arm_line)
                if self.at_kw("if"):
                    raise Rt2Sa3Error("MatchGuardUnsupported",
                                      self.peek()[2], "match guard")
                self.expect("=>")
                bind = []
                if len(pats) == 1 and pats[0][6]:
                    # batch8 fam-fs: Err(e) on an io::Result
                    # binds a tracked io::Error (e.kind() legal)
                    _io = scrut_ename == "IoResult" and \
                        pats[0][7] == "Err"
                    bind = [(bn, bm, f"{scrut_base}_{slot}", _io)
                            for bn, bm, slot in pats[0][6]]
                elif len(pats) == 1 and pats[0][0] == "binding":
                    if scrut_ename is not None:
                        bind = [("__payload_copy", pats[0][3],
                                 pats[0][4], scrut_ename,
                                 scrut_base)]
                    else:
                        bind = [(pats[0][3], pats[0][4], scrut)]
                body, has_value, terminates, lo, hi, pending = \
                    self.arm_body(indent, result, bind, scrut,
                                  agg_kind)
                arms.append({"pats": pats, "lines": body,
                             "pending": pending,
                             "has_value": has_value,
                             "terminates": terminates,
                             "line": arm_line, "lo": lo, "hi": hi})
        finally:
            self.ctx.pop()
            self.match_scrut = saved_scrut
        self.expect("}")
        if not arms:
            raise Rt2Sa3Error("MatchEmptyUnsupported", kw[2])
        seen, bool_vals, catch_all = {}, set(), False
        for a in arms:
            if catch_all:
                raise Rt2Sa3Error(
                    "MatchUnreachableArmUnsupported", a["line"],
                    "arm after catch-all (_ / binding); sa3 dispatch "
                    "would still reach it, so it is rejected")
            if len(a["pats"]) == 1 and \
                    a["pats"][0][0] in ("default", "binding"):
                catch_all = True
            for p in a["pats"]:
                if p[0] != "case":
                    continue
                if p[2] in seen:
                    raise Rt2Sa3Error("MatchDuplicateCase", a["line"],
                                      p[1])
                seen[p[2]] = a["line"]
                if p[5]:
                    bool_vals.add(int(p[1]))
        enum_cover = {}
        for a in arms:
            for p in a["pats"]:
                if p[0] == "case" and p[1] and "." in p[1]:
                    en, vn = p[1].split(".", 1)
                    enum_cover.setdefault(en, set()).add(vn)
                elif p[0] == "case" and p[1] in self.variant_of:
                    en = self.variant_of[p[1]][0]
                    enum_cover.setdefault(en, set()).add(p[1])
        enum_exhaustive = any(
            vs == self.payload_variants(en)
            for en, vs in enum_cover.items()
            if en in self.enums or en in self.builtins)
        if scrut_ename is not None:
            covered_tags = {p[2][1] for a in arms for p in a["pats"]
                            if p[0] == "case" and p[2][0] == "int"}
            all_tags = {self.variant_info(scrut_ename, v)[0]
                        for v in self.payload_variants(scrut_ename)}
            if covered_tags >= all_tags:
                enum_exhaustive = True
        if not catch_all and bool_vals != {0, 1} and \
                not enum_exhaustive:
            raise Rt2Sa3Error(
                "MatchNonExhaustiveUnsupported", kw[2],
                "add a _ / binding arm (or cover true and false); "
                "a silent miss value is not emitted")
        lines = [pad + l for l in scrut_lines]
        if agg_kind is not None:
            lines += [f"{pad}let mut {r} = 0" for r in result]
        else:
            lines.append(f"{pad}let mut {result} = 0")
        if flag:
            lines.append(f"{pad}let mut {flag} = 0")
        lines.append(f"{pad}match {scrut} {{")
        for a in arms:
            for k, p in enumerate(a["pats"]):
                label = "_" if p[0] in ("default", "binding") else p[1]
                lines.append(f"{pad} {label} => {{")
                body = a["lines"] if k == 0 else \
                    self._dup_arm_body(a)
                lines += body
                lines.append(f"{pad} }}")
        lines.append(f"{pad}}}")
        if flag:
            prop = [f"{pad} break"]
            for c in reversed(self.ctx):
                if c["kind"] in ("while", "loop", "for"):
                    break
                if c["kind"] == "match":
                    prop = ([f"{pad} {c['flag']} = 1"]
                            if c["flag"] else []) + [f"{pad} break"]
                    break
            lines.append(f"{pad}if {flag} {{")
            lines += prop
            lines.append(f"{pad}}}")
        return lines, result, arms

    def _dup_arm_body(self, arm):
        """Copy an or-pattern arm body, renaming temps allocated
        while parsing it so each sa3 arm owns its temps. The match
        result / scrutinee / break flag predate the body and keep
        their names."""
        mapping = {}
        def sub(m):
            name, num = m.group(0), int(m.group(2))
            if not (arm["lo"] < num <= arm["hi"]):
                return name
            if name not in mapping:
                if m.group(1) == "t":
                    mapping[name] = self.fresh()
                elif m.group(1) == "b":
                    mapping[name] = self.fresh_flag()
                else:
                    mapping[name] = self.fresh().replace(
                        "__rt_t", "__rt_" + m.group(1))
            return mapping[name]
        return [re.sub(r"__rt_([tbus])(\d+)", sub, l)
                for l in arm["lines"]]

    def if_stmt(self, indent):
        pad = " " * indent
        self.expect("ID")  # if
        pre = []
        self.no_struct_lit = True
        cond = self.expr(pre)
        self.no_struct_lit = False
        self.reject_agg_cond(cond, self.peek()[2])
        body = self.block(indent + 1)
        # Condition is evaluated exactly once here, so its
        # pre-statements (calls, short-circuit blocks) hoist
        # directly before the branch. For else-if this whole
        # form sits inside the else block / after a returning
        # then-branch, so it still only runs when reached.
        lines = [pad + l for l in pre] + [f"{pad}if ({cond}) != 0 {{"] + body
        if self.at_kw("else"):
            self.next()
            then_returns = body and body[-1].strip().startswith("return")
            if then_returns:
                # expander emits no end label when both branches
                # return; sequential form is equivalent here.
                if self.at_kw("if"):
                    return lines + [f"{pad}}}"] + self.if_stmt(indent)
                return lines + [f"{pad}}}"] + self.block(indent + 1)
            if self.at_kw("if"):
                inner = self.if_stmt(indent + 1)
                lines.append(f"{pad}}} else {{")
                lines += inner
                lines.append(f"{pad}}}")
            else:
                ebody = self.block(indent + 1)
                lines.append(f"{pad}}} else {{")
                lines += ebody
                lines.append(f"{pad}}}")
        else:
            lines.append(f"{pad}}}")
        return lines

    def _fn_trait_ty(self, t):
        """`(params) [-> ret]` after fn/Fn/FnMut/FnOnce: (arity,
        ret_kind). Shared by fn(..), impl Fn(..), &dyn Fn(..),
        dyn Fn(..) (batch8 fam-dyn)."""
        self.expect("(")
        n = 0
        if self.peek()[0] != ")":
            while True:
                k = self.ty()[0]
                if k not in ("scalar", "enum", "struct",
                             "payload"):
                    raise Rt2Sa3Error("ClosureParamUnsupported",
                                      t[2], k)
                n += 1
                if not self.accept(","): break
                if self.peek()[0] == ")": break
        self.expect(")")
        ret_kind = None
        if self.accept("->"):
            if self.peek()[0] == "(" and \
                    self.peek(1)[0] == ")":
                self.next(); self.next()
            else:
                k, v = self.ty()
                if k in self.AGG_KINDS:
                    ret_kind = (k, v)
                elif k in ("closure", "dynfn", "boxdynfn"):
                    raise Rt2Sa3Error(
                        "ClosureReturnUnsupported", t[2], k)
                elif k == "dyntrait":
                    raise Rt2Sa3Error(
                        "DynReturnUnsupported", t[2],
                        "dyn Trait return")
        return n, ret_kind

    def _dyn_ty(self, t, form):
        """Type after `dyn` (cursor past it). form: 'ref' /
        'refmut' (&dyn), 'bare' (dyn alone: only Fn, as a
        Vec/Box element), 'box' (Box<dyn ..>).
        &dyn Fn(..) -> T is the existing closure kind, so the
        closure-param specialisation eats it unchanged;
        &dyn Trait is ('dyntrait', trait, form) specialised
        per concrete struct at call sites (batch8 fam-dyn).
        No vtable is emitted: dispatch is static per concrete
        type, exactly like impl Trait here."""
        nt = self.peek()
        if nt[0] == "ID" and nt[1] in ("Fn", "FnMut", "FnOnce"):
            self.next()
            if self.peek()[0] == "<":
                raise Rt2Sa3Error(
                    "ClosureParamUnsupported", t[2],
                    "dyn Fn<...> parenthesised form only")
            n, ret_kind = self._fn_trait_ty(nt)
            if self.peek()[0] == "+":
                raise Rt2Sa3Error("DynBoundUnsupported",
                                  self.peek()[2],
                                  "dyn Fn + bound")
            if form in ("ref", "refmut"):
                return "closure", n, ret_kind
            if form == "box":
                return "boxdynfn", n, ret_kind
            return "dynfn", n, ret_kind
        if nt[0] == "ID" and nt[1] in self.traits:
            self.next()
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("TraitGenericUnsupported",
                                  nt[2], nt[1] + "<...>")
            if self.peek()[0] == "+":
                raise Rt2Sa3Error("DynBoundUnsupported",
                                  self.peek()[2],
                                  "dyn " + nt[1] + " + bound")
            if form == "bare":
                raise Rt2Sa3Error(
                    "DynUnsupported", t[2],
                    "bare dyn " + nt[1] + " is unsized; "
                    "use &dyn " + nt[1])
            if form == "box":
                raise Rt2Sa3Error(
                    "DynBoxUnsupported", t[2],
                    "Box<dyn " + nt[1] + "> trait object "
                    "escape not modelled")
            return "dyntrait", nt[1], form
        if nt[0] == "ID":
            raise Rt2Sa3Error("TraitUnknown", nt[2],
                              "dyn " + nt[1])
        raise Rt2Sa3Error("DynUnsupported", t[2], "dyn")

    def ty(self):
        """Return ('scalar', sa3 type), ('struct', name),
        ('enum', name), ('tuple', arity), ('array', length),
        or a batch6 reference kind (REF_KINDS)."""
        t = self.peek()
        if t[0] == "(":
            self.next()
            n = 0
            if self.peek()[0] != ")":
                while True:
                    k = self.ty()[0]
                    if k in REF_KINDS:
                        raise Rt2Sa3Error(
                            "BorrowContainerUnsupported", t[2],
                            "reference in a tuple type")
                    if k not in ("scalar", "enum"):
                        raise Rt2Sa3Error("TupleElemTypeUnsupported",
                                          t[2], k)
                    n += 1
                    if not self.accept(","): break
                    if self.peek()[0] == ")": break
            self.expect(")")
            if n < 2:
                raise Rt2Sa3Error("TupleArityUnsupported", t[2])
            return "tuple", n
        if t[0] == "[":
            self.next()
            et = self.peek()
            k = self.ty()[0]
            if k in REF_KINDS:
                raise Rt2Sa3Error(
                    "BorrowContainerUnsupported", t[2],
                    "reference in an array type")
            if self.peek()[0] == "]":
                raise Rt2Sa3Error(
                    "SliceTypeUnsupported", t[2],
                    "bare [i64] is unsized; use &[i64]")
            if k not in ("scalar", "enum"):
                raise Rt2Sa3Error("ArrayElemTypeUnsupported", t[2], k)
            self.expect(";")
            ln = self.expect("INT")
            self.expect("]")
            return "array", int(ln[1])
        t = self.next()
        if t[0] == "ID" and t[1] == "Self" and \
                self.current_impl is not None:
            return "struct", self.current_impl
        if t[0] == "ID" and t[1] in self.type_params:
            return "scalar", "i64"
        if t[0] == "ID" and t[1] == "Self":
            if self.peek()[0] == "::":
                raise Rt2Sa3Error("TraitAssocTypeUnsupported", t[2],
                                  "Self::Item")
            if self.cur_impl_struct is not None:
                return "struct", self.cur_impl_struct
            raise Rt2Sa3Error("SelfUnsupported", t[2],
                              "Self outside impl")
        if t[0] == "ID" and t[1] in self.traits:
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("TraitGenericUnsupported", t[2],
                                  t[1] + "<...>")
            raise Rt2Sa3Error("TraitTypeUnsupported", t[2],
                              t[1] + " as a type (dyn/impl bound "
                              "not modelled)")
        if t[0] == "ID" and t[1] in self.aliases and \
                self.peek()[0] not in ("<", "::"):
            # resolve alias chain to its target kind
            target, seen = t[1], set()
            while target in self.aliases and target not in seen:
                seen.add(target)
                target = self.aliases[target]
            if target in TYPES:
                return "scalar", TYPES[target]
            if target in ("f32", "f64"):
                return "float", target
            if target == "String":
                return "string", "String"
            if target in self.payload_enums:
                return "payload", target
            if target in self.enums:
                return "enum", target
            if target in self.structs:
                return "struct", target
            raise Rt2Sa3Error("TypeAliasUnsupported", t[2], t[1])
        if t[0] == "&":
            # batch6: &T / &mut T scalar, &P / &mut P struct.
            # &str / &String stays the batch5 flat string copy;
            # &mut String, container refs and nested refs loud.
            mut = bool(self.accept("ID", "mut"))
            nt = self.peek()
            if nt[0] in ("&", "&&"):
                raise Rt2Sa3Error("BorrowNestedUnsupported",
                                  nt[2], "& &T")
            if nt[0] == "[":
                if mut:
                    raise Rt2Sa3Error(
                        "BorrowUnsupported", t[2],
                        "&mut [i64]")
            if nt[0] == "[":
                self.next()
                et = self.peek()
                k = self.ty()[0]
                if k != "scalar" or et[1] != "i64":
                    raise Rt2Sa3Error(
                        "SliceElemTypeUnsupported", et[2],
                        f"&[{et[1]}]: only &[i64] in this "
                        "prototype")
                if self.peek()[0] == ";":
                    raise Rt2Sa3Error(
                        "SliceTypeUnsupported", t[2],
                        "&[i64; n] array borrow; use &[i64]")
                self.expect("]")
                return "slice", "i64"
            if nt[0] == "ID" and nt[1] in ("str", "String"):
                if mut:
                    raise Rt2Sa3Error("BorrowUnsupported", t[2],
                                      "&mut String")
                self.next()
                if self.peek()[0] in ("<", "::"):
                    raise Rt2Sa3Error("GenericUnsupported", t[2],
                                      "&" + nt[1])
                return "string", "str"
            if nt[0] in ("(", "["):
                raise Rt2Sa3Error(
                    "BorrowContainerUnsupported", nt[2],
                    "reference to a tuple/array")
            if nt[0] != "ID":
                raise Rt2Sa3Error("BorrowUnsupported", t[2], "&")
            if nt[1] in ("std", "core", "path", "time"):
                # &std::path::Path / &std::time::Duration: flat
                # copies of the small std values (batch8)
                segs, j = [nt[1]], self.i
                while self.toks[j + 1][0] == "::" and \
                        self.toks[j + 2][0] == "ID":
                    segs.append(self.toks[j + 2][1]); j += 2
                if segs in (["std", "path", "Path"],
                            ["path", "Path"]) and \
                        self.cont_builtin["Path"]:
                    if mut:
                        raise Rt2Sa3Error(
                            "BorrowUnsupported", t[2], "&mut Path")
                    self.i = j + 1
                    return "path", "i64"
                if segs in (["std", "time", "Duration"],
                            ["core", "time", "Duration"],
                            ["time", "Duration"]) and \
                        self.cont_builtin["Duration"]:
                    self.i = j + 1
                    return "duration", "i64"
            self.next()
            name = nt[1]
            if name == "Path" and self.cont_builtin["Path"]:
                if mut:
                    raise Rt2Sa3Error("BorrowUnsupported", t[2],
                                      "&mut Path")
                return "path", "i64"
            if name == "Duration" and \
                    self.cont_builtin["Duration"]:
                return "duration", "i64"
            if name in CONT_PREFIX.values() and \
                    self.cont_builtin[name]:
                raise Rt2Sa3Error(
                    "BorrowContainerUnsupported", nt[2],
                    f"&{name} container reference")
            if name == "dyn":
                return self._dyn_ty(nt, "refmut" if mut
                                    else "ref")
            if name in ("Vec", "Option", "Result") or \
                    name in self.payload_enums or \
                    name in self.builtins:
                raise Rt2Sa3Error(
                    "BorrowContainerUnsupported", nt[2],
                    f"&{name} container reference")
            if name == "Self":
                impl = self.current_impl or self.cur_impl_struct
                if impl is None:
                    raise Rt2Sa3Error("SelfUnsupported", nt[2],
                                      "&Self outside impl")
                return ("refmutstruct" if mut else "refstruct",
                        impl)
            target = self._resolve_alias(name)
            if target in ("f32", "f64"):
                raise Rt2Sa3Error(
                    "BorrowFloatUnsupported", nt[2],
                    f"&{'mut ' if mut else ''}{target} parameter "
                    "not modelled; pass by value")
            if target in TYPES:
                return ("refmut" if mut else "ref",
                        TYPES[target])
            if target in self.enums and \
                    target not in self.payload_enums:
                return ("refmut" if mut else "ref", "i64")
            if target in self.structs:
                return ("refmutstruct" if mut else "refstruct",
                        target)
            if name in self.type_params:
                return ("refmut" if mut else "ref", "i64")
            if target == "String":
                if mut:
                    raise Rt2Sa3Error("BorrowUnsupported", t[2],
                                      "&mut String")
                return "string", "str"
            raise Rt2Sa3Error("BorrowUnsupported", nt[2],
                              "&" + name)
        if t[0] == "&&":
            raise Rt2Sa3Error("BorrowNestedUnsupported", t[2],
                              "&&T")
        if t[0] == "ID" and t[1] == "String":
            if self.peek()[0] in ("<", "::"):
                raise Rt2Sa3Error("GenericUnsupported", t[2],
                                  "String")
            return "string", "String"
        if t[0] == "ID" and t[1] == "str":
            raise Rt2Sa3Error("StringTypeUnsupported", t[2],
                              "bare str is unsized; use &str")
        if t[0] == "ID" and (
                (t[1] in CONT_PREFIX.values() and
                 self.cont_builtin[t[1]]) or
                (t[1] in ("std", "collections", "core", "time",
                          "path", "cmp", "io", "fs") and
                 self.peek()[0] == "::")):
            # HashMap<i64, i64> / HashSet<i64> / BTreeMap<K, i64>
            # / VecDeque<scalar> / Duration / PathBuf / &Path
            # (batch6/8) and std::cmp::Ordering. A std:: path
            # that is not one of these falls through to the Vec
            # branch only if it names Vec; anything else is the
            # path reject it is (tokens consumed).
            segs = [t[1]]
            while self.peek()[0] == "::" and \
                    self.peek(1)[0] == "ID":
                self.next()
                segs.append(self.next()[1])
            if segs in (["std", "cmp", "Ordering"],
                        ["core", "cmp", "Ordering"],
                        ["cmp", "Ordering"]) and \
                    self.ordering_builtin:
                if self.peek()[0] == "<":
                    raise Rt2Sa3Error("GenericUnsupported",
                                      t[2], "Ordering")
                return "enum", "Ordering"
            if segs[-1] in self.STD_CTOR and \
                    self.cont_builtin[segs[-1]] and \
                    segs[:-1] in self.STD_CTOR[segs[-1]][1]:
                kind = self.STD_CTOR[segs[-1]][0]
                prefix = segs[-1]
                if kind == "path":
                    raise Rt2Sa3Error(
                        "PathTypeUnsupported", t[2],
                        "bare Path is unsized; use &Path or "
                        "PathBuf")
                if kind in ("duration", "pathbuf"):
                    if self.peek()[0] == "<":
                        raise Rt2Sa3Error(
                            "GenericUnsupported", t[2], prefix)
                    return kind, "i64"
                if self.peek()[0] != "<":
                    raise Rt2Sa3Error(
                        "GenericUnsupported", t[2],
                        prefix + " needs <...> type args")
                self.next()
                args = []
                while True:
                    at = self.peek()
                    k, _v = self.ty()
                    args.append((at, k))
                    if not self.accept(","):
                        break
                self.expect_gt()
                kind = self._cont_turbo_kind(kind, prefix, args,
                                             t[2])
                return kind, "i64"
            if segs in (["std", "io", "Result"],
                        ["io", "Result"]):
                # batch8 fam-fs: std::io::Result<T>, scalar or
                # unit T, as the IoResult payload builtin
                # (tag + Ok value / Err kind-code). Aggregate T
                # (Vec<u8>/String, the fs::read shapes) is a
                # loud named reject, not a silent flatten.
                if "IoResult" not in self.builtins:
                    raise Rt2Sa3Error(
                        "IoUnsupported", t[2],
                        "std::io::Result: Result builtin "
                        "shadowed in this file")
                if self.peek()[0] != "<":
                    raise Rt2Sa3Error(
                        "GenericUnsupported", t[2],
                        "std::io::Result needs <T>")
                self.next()
                if self.peek()[0] == "(" and \
                        self.peek(1)[0] == ")":
                    self.next(); self.next()
                else:
                    et = self.peek()
                    k, _kv = self.ty()
                    if k in REF_KINDS:
                        raise Rt2Sa3Error(
                            "BorrowContainerUnsupported", t[2],
                            "reference in std::io::Result<...>")
                    if k not in ("scalar", "enum"):
                        raise Rt2Sa3Error(
                            "IoResultPayloadUnsupported", et[2],
                            f"std::io::Result<{et[1]}>: only "
                            "scalar/unit T in this prototype "
                            "(aggregate payload not modelled)")
                if self.accept(","):
                    raise Rt2Sa3Error(
                        "GenericArity", t[2],
                        "std::io::Result wants 1 type arg")
                self.expect_gt()
                return "payload", "IoResult"
            if segs in (["std", "io", "Error"], ["io", "Error"]):
                # kind-code word; tracked via self.io_errors at
                # binding sites so e.kind() is legal only here
                if self.peek()[0] in ("<", "::"):
                    raise Rt2Sa3Error(
                        "IoUnsupported", t[2],
                        "std::io::Error<...>/path type")
                return "ioerror", "i64"
            if segs in (["std", "io", "ErrorKind"],
                        ["io", "ErrorKind"]):
                if self.peek()[0] in ("<", "::"):
                    raise Rt2Sa3Error(
                        "IoUnsupported", t[2],
                        "std::io::ErrorKind<...>/path type")
                return "scalar", "i64"
            if segs[:2] == ["std", "fs"] or segs[:1] == ["fs"]:
                # batch8 fam-fs: SA run has no real file IO
                # (libc externs unknown to the interpreter,
                # fd_* constant stubs); an fs type would need
                # a virtual filesystem to mean anything.
                raise Rt2Sa3Error(
                    "FsUnsupported", t[2],
                    "::".join(segs) + ": no real file IO in "
                    "SA run (verified: libc open/read/write "
                    "unknown extern, fd_open/fd_read constant "
                    "stubs); refusing a virtual filesystem")
            if segs[:2] == ["std", "io"] or segs[:1] == ["io"]:
                raise Rt2Sa3Error(
                    "IoUnsupported", t[2],
                    "::".join(segs) + " type not modelled "
                    "(only io::Result/Error/ErrorKind)")
            if segs[-1] == "Vec" and self.vec_builtin and \
                    segs[:-1] in (["std", "vec"], ["alloc", "vec"],
                                  ["vec"]):
                # std::vec::Vec<i64>: rewind is impossible, parse
                # the <i64> here exactly like the Vec branch
                if self.peek()[0] != "<":
                    raise Rt2Sa3Error("GenericUnsupported", t[2],
                                      "Vec needs <i64>")
                self.next()
                et = self.peek()
                tyv = self.ty()
                k, kv = tyv[0], tyv[1]
                if k in ("dynfn", "boxdynfn"):
                    self.expect_gt()
                    return "vecdynfn", tyv[1], tyv[2]
                if k == "vec":
                    self.expect_gt()
                    return "vecvec", "i64"
                if k == "payload" and kv == "Option":
                    self.expect_gt()
                    return "vecopt", "i64"
                if k != "scalar":
                    raise Rt2Sa3Error(
                        "VecElemTypeUnsupported", et[2],
                        f"Vec<{et[1]}>: only scalar-element "
                        "Vec<T> and nested Vec forms in this "
                        "prototype")
                self.expect_gt()
                return "vec", "i64"
            raise Rt2Sa3Error("PathUnsupported", t[2],
                              "::".join(segs))
        if t[0] == "ID" and self.vec_builtin and (
                t[1] == "Vec" or
                (t[1] in ("std", "alloc") and
                 self.peek()[0] == "::")):
            # Vec<T> / std::vec::Vec<T>, T scalar (batch6:
            # corpus Vec<i32>/Vec<u8>/Vec<u64> first wall;
            # every scalar type is one i64 word here, TYPES,
            # so the element type is erased exactly like a
            # scalar binding / Option<T> payload slot)
            segs = [t[1]]
            while self.peek()[0] == "::" and \
                    self.peek(1)[0] == "ID":
                self.next()
                segs.append(self.next()[1])
            if segs[-1] == "Vec" and segs[:-1] in (
                    [], ["std", "vec"], ["alloc", "vec"], ["vec"]):
                if self.peek()[0] != "<":
                    raise Rt2Sa3Error("GenericUnsupported", t[2],
                                      "Vec needs <scalar>")
                self.next()
                et = self.peek()
                tyv = self.ty()
                k, kv = tyv[0], tyv[1]
                if k in ("dynfn", "boxdynfn"):
                    self.expect_gt()
                    return "vecdynfn", tyv[1], tyv[2]
                if k == "vec":
                    self.expect_gt()
                    return "vecvec", "i64"
                if k == "payload" and kv == "Option":
                    self.expect_gt()
                    return "vecopt", "i64"
                if k != "scalar":
                    raise Rt2Sa3Error(
                        "VecElemTypeUnsupported", et[2],
                        f"Vec<{et[1]}>: only scalar-element "
                        "Vec<T>, Vec<Vec<scalar>> and "
                        "Vec<Option<scalar>> in this prototype")
                self.expect_gt()
                return "vec", "i64"
            # not a Vec path: fall through is impossible (tokens
            # consumed), name it as the path reject it is
            raise Rt2Sa3Error("PathUnsupported", t[2],
                              "::".join(segs))
        if t[0] == "ID" and t[1] in ("Error", "ErrorKind") and \
                t[1] in self.io_imports and \
                t[1] not in self.structs and \
                t[1] not in self.enums:
            if self.peek()[0] in ("<", "::"):
                raise Rt2Sa3Error("IoUnsupported", t[2], t[1])
            return ("ioerror", "i64") if t[1] == "Error" \
                else ("scalar", "i64")
        if t[0] == "ID" and t[1] in self.builtins:
            # Option<T> / Result<T, E>, scalar slots only;
            # Result<T> 1-arg is io::Result when imported
            # (batch8 fam-fs use std::io::Result)
            want = 1 if t[1] == "Option" else 2
            if self.peek()[0] != "<":
                raise Rt2Sa3Error("GenericUnsupported", t[2],
                                  t[1] + " needs <...>")
            self.next()
            n = 0
            inner_kind = None
            while True:
                k, kv = self.ty()
                if k in REF_KINDS:
                    raise Rt2Sa3Error(
                        "BorrowContainerUnsupported", t[2],
                        f"reference in {t[1]}<...>")
                if k == "vec" and t[1] == "Option":
                    inner_kind = "optvec"
                elif k not in ("scalar", "enum"):
                    raise Rt2Sa3Error("EnumPayloadTypeUnsupported",
                                      t[2], f"{t[1]}<{k}>")
                n += 1
                if not self.accept(","): break
            self.expect_gt()
            if inner_kind is not None:
                if n != 1:
                    raise Rt2Sa3Error(
                        "GenericArity", t[2],
                        "Option wants 1 type arg")
                return inner_kind, "i64"
            if t[1] == "Result" and n == 1 and \
                    "Result" in self.io_imports:
                return "payload", "IoResult"
            if n != want:
                raise Rt2Sa3Error("GenericArity", t[2],
                                  f"{t[1]} wants {want} type args")
            return "payload", t[1]
        if t[0] == "ID" and t[1] in self.enums:
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("GenericUnsupported", t[2], t[1])
            if self.peek()[0] == "::":
                raise Rt2Sa3Error("PathUnsupported", t[2], t[1] + "::")
            if t[1] in self.payload_enums:
                return "payload", t[1]
            return "enum", t[1]
        if t[0] == "ID" and t[1] in TYPES:
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("GenericUnsupported", t[2], t[1])
            return "scalar", TYPES[t[1]]
        if t[0] == "ID" and t[1] in ("f32", "f64"):
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("GenericUnsupported", t[2], t[1])
            return "float", t[1]
        if t[0] == "ID" and t[1] in ("f16", "f128"):
            raise Rt2Sa3Error("FloatWidthUnsupported", t[2], t[1])
        if t[0] == "ID" and t[1] in self.structs:
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("GenericUnsupported", t[2], t[1])
            if self.peek()[0] == "::":
                raise Rt2Sa3Error("PathUnsupported", t[2], t[1] + "::")
            return "struct", t[1]
        if t[0] == "ID" and t[1] == "fn" and self.peek()[0] == "(":
            # fn(i64, ...) -> T closure parameter type; T may be
            # an aggregate kind (batch5)
            n, ret_kind = self._fn_trait_ty(t)
            return "closure", n, ret_kind
        if t[0] == "ID" and t[1] == "impl" and \
                self.peek()[0] == "ID" and \
                self.peek()[1] in ("Fn", "FnMut", "FnOnce"):
            ft = self.next()  # Fn
            if self.peek()[0] == "(":
                n, ret_kind = self._fn_trait_ty(ft)
                return "closure", n, ret_kind
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("ClosureParamUnsupported", t[2],
                                  "impl Fn<...> parenthesised form "
                                  "only")
            raise Rt2Sa3Error("ImplTraitUnsupported", t[2],
                              "impl Trait")
        if t[0] == "ID" and t[1] == "impl" and \
                self.peek()[0] == "ID":
            # impl Trait parameter (batch8 fam-dyn): specialised
            # per concrete struct like &dyn Trait
            nt = self.next()
            if nt[1] not in self.traits:
                raise Rt2Sa3Error("TraitUnknown", nt[2],
                                  "impl " + nt[1])
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("TraitGenericUnsupported",
                                  nt[2], nt[1] + "<...>")
            if self.peek()[0] == "+":
                raise Rt2Sa3Error("DynBoundUnsupported",
                                  self.peek()[2],
                                  "impl " + nt[1] + " + bound")
            return "dyntrait", nt[1], "impl"
        if t[0] == "ID" and t[1] == "dyn":
            return self._dyn_ty(t, "bare")
        if t[0] == "ID" and t[1] == "Box" and \
                self.peek()[0] == "<":
            # Box<dyn Fn(..) -> T> only (batch8): a let-bound
            # closure; Box<dyn Trait> / Box<T> stay loud
            self.next()
            if self.peek()[0] == "ID" and \
                    self.peek()[1] == "dyn":
                dt = self.next()
                kind = self._dyn_ty(dt, "box")
                self.expect_gt()
                return kind
            raise Rt2Sa3Error("BoxUnsupported", t[2],
                              "Box<T> (only Box<dyn Fn(..)> "
                              "let binding)")
        if t[0] == "ID":
            if t[1] == "impl":
                raise Rt2Sa3Error("ImplTraitUnsupported", t[2], "impl Trait")
            if t[1] in REJECT_KW:
                raise Rt2Sa3Error(REJECT_KW[t[1]], t[2], t[1])
            if self.peek()[0] == "<":
                # Vec<i64> / Option<i64> / Foo<3> / i64<..>: generic
                # type application, whatever the head name is
                raise Rt2Sa3Error("GenericUnsupported", t[2],
                                  t[1] + "<...>")
            if self.peek()[0] == "::":
                # qualified path type; generic if <...> appears in it
                i = self.i
                while self.toks[i][0] not in (",", ")", ";", "=", "->",
                                               "{", "}", "EOF"):
                    if self.toks[i][0] == "<":
                        raise Rt2Sa3Error("GenericUnsupported", t[2],
                                          t[1] + "::...<...>")
                    i += 1
                raise Rt2Sa3Error("PathUnsupported", t[2], t[1] + "::")
            if t[1] in TYPES:
                return TYPES[t[1]]
            if self.peek()[0] == "(" and \
                    self.generic_in_span("(", ")", self.i + 1):
                raise Rt2Sa3Error("GenericUnsupported", t[2], t[1] + "(...<...>)")
            raise Rt2Sa3Error("TypeUnsupported", t[2], t[1])
        if t[0] in ("[", "("):
            # [Vec<i64>; 3] / (Vec<i64>, i64): generic inside a
            # container type is still generic, name it so
            if self.generic_in_span(t[0], "]" if t[0] == "[" else ")"):
                raise Rt2Sa3Error("GenericUnsupported", t[2],
                                  t[0] + "...<...>")
            raise Rt2Sa3Error("TypeUnsupported", t[2], repr(t[1]))
        if t[0] == "*":
            i = self.i
            while self.toks[i][0] not in (",", ")", ";", "=", "->",
                                           "{", "}", "EOF"):
                if self.toks[i][0] == "<":
                    raise Rt2Sa3Error("GenericUnsupported", t[2], "*...<...>")
                i += 1
            raise Rt2Sa3Error("DerefUnsupported", t[2],
                              "*const/*mut raw pointer type")
        if t[0] == "<":
            # <T as Trait>::Item qualified-self type
            raise Rt2Sa3Error("GenericUnsupported", t[2], "<... as ...>::")
        raise Rt2Sa3Error("TypeUnsupported", t[2], repr(t[1]))

    def generic_in_span(self, open_kind, close_kind, start=None):
        """From just after an opener, is there a `<` before its match?"""
        i, depth = (self.i if start is None else start), 1
        while i < len(self.toks):
            kind = self.toks[i][0]
            if kind == "EOF":
                return False
            if kind == open_kind:
                depth += 1
            elif kind == close_kind:
                depth -= 1
                if depth == 0:
                    return False
            elif kind == "<" and depth >= 1:
                return True
            i += 1
        return False

    def prescan_structs(self):
        # pass 1: collect top-level struct decls so a struct may be
        # used before its declaration; decls are hoisted above all
        # fns in the output because sa3 registers them in line order.
        # Malformed decls are not registered here; item() rejects
        # them loudly when it reaches the declaration.
        toks, depth, i = self.toks, 0, 0
        while i < len(toks):
            t = toks[i]
            if t[0] == "{":
                depth += 1
            elif t[0] == "}":
                depth -= 1
            elif depth == 0 and t[0] == "ID" and t[1] == "struct" and \
                    toks[i+1][0] == "ID" and toks[i+2][0] == "{":
                name, fields, j, ok = toks[i+1][1], [], i + 3, True
                while toks[j][0] != "}":
                    if toks[j][0] == "ID" and toks[j][1] == "pub":
                        j += 1
                        if toks[j][0] == "(":
                            while toks[j][0] != ")": j += 1
                            j += 1
                    if toks[j][0] == "ID" and toks[j+1][0] == ":" and \
                            toks[j+2][0] == "ID":
                        fields.append((toks[j][1], toks[j+2][1]))
                        j += 3
                        if toks[j][0] == ",": j += 1
                    else:
                        ok = False; break
                if ok:
                    self.structs[name] = fields
                i = j
            i += 1

    DERIVE_OK = ("Clone", "Copy", "PartialEq", "Eq",
                 "PartialOrd", "Ord")

    def prescan_derives(self):
        """#[derive(Clone/Ord/...)] on a top-level struct: register
        the trait set before any fn body is parsed (Rust item order
        is free, so clone/cmp may precede the decl). Only traits
        whose generated surface this transpiler implements are
        registered; any other derive trait, or derive on a
        non-struct item, stays a loud AttributeUnsupported at
        item() time (skip_attrs_pub + pending check)."""
        toks, depth, i = self.toks, 0, 0
        while i < len(toks):
            t = toks[i]
            if t[0] == "{":
                depth += 1
            elif t[0] == "}":
                depth -= 1
            elif depth == 0 and t[0] == "#" and \
                    toks[i + 1][0] == "[" and \
                    toks[i + 2][0] == "ID" and \
                    toks[i + 2][1] == "derive" and \
                    toks[i + 3][0] == "(":
                traits, j = [], i + 4
                while toks[j][0] != ")":
                    if toks[j][0] == "ID":
                        traits.append(toks[j][1])
                    j += 1
                # skip further attrs / pub to the item keyword
                j += 2  # past ) ]
                while True:
                    if toks[j][0] == "#" and toks[j + 1][0] == "[":
                        d = 0
                        j += 1
                        while True:
                            if toks[j][0] == "[":
                                d += 1
                            elif toks[j][0] == "]":
                                d -= 1
                                if d == 0:
                                    break
                            j += 1
                        j += 1
                    elif toks[j][0] == "ID" and toks[j][1] == "pub":
                        j += 1
                        if toks[j][0] == "(":
                            while toks[j][0] != ")":
                                j += 1
                            j += 1
                    else:
                        break
                if toks[j][0] == "ID" and toks[j][1] == "struct" and \
                        toks[j + 1][0] == "ID" and \
                        all(x in self.DERIVE_OK for x in traits):
                    self.derives.setdefault(
                        toks[j + 1][1], set()).update(traits)
                i = j
            i += 1

    def prescan_aliases(self):
        """type Name = Target; at top level (scalar/enum/struct
        target or alias chain). Generic/container alias is not
        registered; item() rejects it loudly."""
        toks, depth, i = self.toks, 0, 0
        while i < len(toks):
            t = toks[i]
            if t[0] == "{": depth += 1
            elif t[0] == "}": depth -= 1
            elif depth == 0 and t[0] == "ID" and t[1] == "type" and \
                    toks[i+1][0] == "ID" and toks[i+2][0] == "=" and \
                    toks[i+3][0] == "ID" and toks[i+4][0] == ";":
                self.aliases[toks[i+1][1]] = toks[i+3][1]
                i += 4
            i += 1

    def _arity_at(self, open_idx):
        toks, depth, arity, j = self.toks, 0, 0, open_idx
        while j < len(toks):
            if toks[j][0] == "(": depth += 1
            elif toks[j][0] == ")":
                depth -= 1
                if depth == 0: break
            elif toks[j][0] == "," and depth == 1: arity += 1
            j += 1
        inner = toks[open_idx+1:j]
        # trailing comma does not add a param
        if inner and inner[-1][0] == ",":
            arity -= 1
        return (arity + 1 if inner else 0), j

    def _std_kind_of_vals(self, vals):
        """Exact token-value shape of a std flat kind type
        (batch8): HashMap/HashSet/BTreeMap/VecDeque with their
        modelled type args, Duration, PathBuf, &Path/&Duration
        flat copies, with std::/core:: path prefixes. Returns
        the kind or None; ty() stays the loud checker for
        near-miss shapes."""
        vals = list(vals)
        coll = ([], ["std", "::", "collections", "::"],
                ["collections", "::"])
        shapes = [
            (["HashMap", "<", "i64", ",", "i64", ">"],
             "hashmap", "HashMap", coll),
            (["HashSet", "<", "i64", ">"],
             "hashset", "HashSet", coll),
            (["BTreeMap", "<", "i64", ",", "i64", ">"],
             "btreemap", "BTreeMap", coll),
            (["BTreeMap", "<", "String", ",", "i64", ">"],
             "btreestr", "BTreeMap", coll),
            (["Duration"], "duration", "Duration",
             ([], ["std", "::", "time", "::"],
              ["core", "::", "time", "::"],
              ["time", "::"])),
            (["PathBuf"], "pathbuf", "PathBuf",
             ([], ["std", "::", "path", "::"], ["path", "::"])),
            (["&", "Path"], "path", "Path",
             ([], ["std", "::", "path", "::"], ["path", "::"])),
            (["&", "Duration"], "duration", "Duration",
             ([], ["std", "::", "time", "::"],
              ["core", "::", "time", "::"], ["time", "::"])),
            (["&", "mut", "Duration"], "duration", "Duration",
             ([], ["std", "::", "time", "::"],
              ["core", "::", "time", "::"], ["time", "::"])),
        ]
        for rest, kind, name, prefixes in shapes:
            if not self.cont_builtin[name]:
                continue
            for pre in prefixes:
                # &Path path form: & std::path::Path
                cand = pre + rest if rest[0] != "&" else \
                    [rest[0]] + pre + rest[1:]
                if vals == cand:
                    return kind
        if self.cont_builtin["VecDeque"] and \
                len(vals) >= 4 and vals[-4] == "VecDeque" and \
                vals[-3] == "<" and vals[-2] in TYPES and \
                vals[-1] == ">" and \
                vals[:-4] in coll:
            return "vecdeque"
        return None

    def ret_kind_at(self, idx, impl_struct=None):
        """Classify a fn return type at token idx (just past the
        param close paren, or at the `->` itself) for the fn_ret
        registry: aggregate kind or None (scalar/enum/unit/
        closure). Classification only; fn_item's ty() is the
        loud checker, so a malformed aggregate shape still
        rejects there even if a call site read this first."""
        toks = self.toks

        def tok(j):
            return toks[min(j, len(toks) - 1)]

        if tok(idx)[0] != "->":
            return None
        j = idx + 1
        t = tok(j)
        if t[0] == "(":
            if tok(j + 1)[0] == ")":
                return None
            depth, commas, k = 0, 0, j
            while k < len(toks):
                kk = toks[k][0]
                if kk in ("(", "[", "<"):
                    depth += 1
                elif kk in (")", "]", ">"):
                    depth -= 1
                    if depth == 0:
                        break
                elif kk == ">>":
                    depth -= 2
                elif kk == "," and depth == 1:
                    commas += 1
                elif kk == "EOF":
                    break
                k += 1
            return "tuple", commas + 1
        if t[0] == "&":
            nt = tok(j + 1)
            if nt[0] == "ID" and nt[1] in ("str", "String"):
                return "string", "str"
            if nt[0] == "[":
                return "slice", "i64"
            vals, depth = [], 0
            for x in range(j, min(j + 10, len(toks))):
                v = tok(x)[1]
                if v in ("{", ";", ",", ")", "->") and depth == 0:
                    break
                vals.append(v)
            sk = self._std_kind_of_vals(vals)
            if sk is not None:
                return sk, "i64"
            return None
        if t[0] == "[":
            # [T; n]
            k = j + 1
            while tok(k)[0] not in (";", "]", "EOF"):
                k += 1
            if tok(k)[0] == ";" and tok(k + 1)[0] == "INT":
                return "array", int(tok(k + 1)[1])
            return None
        if t[0] == "ID":
            # Vec<i64> / std::vec::Vec<i64>: one more agg kind
            segs, k = [], j
            while tok(k)[0] == "ID":
                segs.append(tok(k)[1]); k += 1
                if tok(k)[0] == "::" and tok(k + 1)[0] == "ID":
                    k += 1; continue
                break
            if self.vec_builtin and segs and segs[-1] == "Vec" and \
                    segs[:-1] in ([], ["std", "vec"],
                                  ["alloc", "vec"], ["vec"]) and \
                    tok(k)[0] == "<":
                vals = [tok(x)[1] for x in range(j, j + 12)]
                nk = self._nested_kind_of_vals(
                    vals[:7] if segs == ["Vec"] else
                    ["Vec"] + vals[len(segs) + 1:len(segs) + 7])
                return nk if nk is not None else ("vec", "i64")
            if t[1] == "Option" and tok(j + 1)[0] == "<":
                vals = [tok(x)[1] for x in range(j, j + 7)]
                nk = self._nested_kind_of_vals(vals)
                if nk is not None:
                    return nk
            vals, depth = [], 0
            for x in range(j, min(j + 14, len(toks))):
                v = tok(x)[1]
                if v == "<":
                    depth += 1
                elif v == ">":
                    depth -= 1
                elif v in ("{", ";", ",", ")", "->") and \
                        depth == 0:
                    break
                vals.append(v)
                if depth == 0 and v == ">":
                    break
            sk = self._std_kind_of_vals(vals)
            if sk is not None:
                return sk, "i64"
            if segs in (["std", "io", "Result"],
                        ["io", "Result"]) and tok(k)[0] == "<":
                # batch8 fam-fs io::Result return; ty() in
                # fn_item is the loud checker for the payload
                return "payload", "IoResult"
            name = t[1]
            if name == "Self" and impl_struct is not None:
                return "struct", impl_struct
            seen = set()
            while name in self.aliases and name not in seen:
                seen.add(name)
                name = self.aliases[name]
            if name in self.structs:
                return "struct", name
            if name == "Result" and "Result" in \
                    self.io_imports and tok(j + 1)[0] == "<":
                # Result<T> 1-arg (no top-level comma before
                # the matching >) is the imported io::Result
                _d, _k, _comma = 0, j + 1, False
                while tok(_k)[0] != "EOF":
                    if tok(_k)[0] in ("<", "(", "["):
                        _d += 1
                    elif tok(_k)[0] in (">", ")", "]"):
                        _d -= 1
                        if _d == 0:
                            break
                    elif tok(_k)[0] == ">>":
                        _d -= 2
                        if _d <= 0:
                            break
                    elif tok(_k)[0] == "," and _d == 1:
                        _comma = True
                    _k += 1
                if not _comma:
                    return "payload", "IoResult"
            if name in self.payload_enums or name in self.builtins:
                return "payload", name
            if name == "String":
                return "string", "String"
            if name == "str":
                # bare str: ty() in fn_item rejects loudly
                return "string", "str"
        return None

    # ---------- batch5 fam-trait: signatures / registry
    def _span_end(self, open_idx):
        """Index just past the bracket matching toks[open_idx]."""
        toks = self.toks
        close = {"(": ")", "{": "}", "[": "]"}[toks[open_idx][0]]
        depth, i = 0, open_idx
        while i < len(toks):
            if toks[i][0] == toks[open_idx][0]:
                depth += 1
            elif toks[i][0] == close:
                depth -= 1
                if depth == 0:
                    return i + 1
            elif toks[i][0] == "EOF":
                break
            i += 1
        raise Rt2Sa3Error("UnterminatedBlock", toks[open_idx][2],
                          toks[open_idx][0])

    def _split_top(self, a, b):
        """Split toks[a:b] on top-level commas -> [(a, b), ...]."""
        toks, parts, depth, start = self.toks, [], 0, a
        for i in range(a, b):
            k = toks[i][0]
            if k in ("(", "[", "{", "<"):
                depth += 1
            elif k in (")", "]", "}", ">"):
                depth -= 1
            elif k == ">>":
                depth -= 2
            elif k == "<<":
                depth += 2
            elif k == "," and depth == 0:
                parts.append((start, i)); start = i + 1
        if start < b:
            parts.append((start, b))
        return parts

    def fn_sig_at(self, fn_idx):
        """Token-level signature of the fn at toks[fn_idx]:
        self kind, [(param name|None, type token values, line)],
        return type token values, terminator ';' (required) or
        '{' (body), and the index just past the item. Generic
        methods and where clauses are loud here so trait/impl
        signatures can be compared before any body is parsed."""
        toks = self.toks
        name_tok = toks[fn_idx + 1]
        if name_tok[0] != "ID":
            raise Rt2Sa3Error("Expected", name_tok[2], "fn name")
        j = fn_idx + 2
        if toks[j][0] == "<":
            depth, bound = 0, False
            while j < len(toks):
                k = toks[j][0]
                if k == "<":
                    depth += 1
                elif k == ">":
                    depth -= 1
                    if depth == 0:
                        j += 1; break
                elif k == ">>":
                    depth -= 2
                    if depth <= 0:
                        j += 1; break
                elif k == ":" and depth == 1:
                    bound = True
                elif k in ("{", ";", "EOF"):
                    break
                j += 1
            raise Rt2Sa3Error(
                "GenericBoundUnsupported" if bound
                else "GenericUnsupported",
                name_tok[2], name_tok[1] + "<...>")
        if toks[j][0] != "(":
            raise Rt2Sa3Error("Expected", toks[j][2],
                              f"( got {toks[j][1]!r}")
        close = self._span_end(j) - 1
        self_kind, params = None, []
        for idx, (a, b) in enumerate(self._split_top(j + 1, close)):
            seg = toks[a:b]
            if not seg:
                continue
            vals = [x[1] for x in seg]
            if "self" in vals:
                if vals == ["self"] or vals == ["mut", "self"]:
                    self_kind = "value"
                elif vals == ["&", "self"]:
                    self_kind = "ref"
                elif vals == ["&", "mut", "self"]:
                    self_kind = "refmut"
                else:
                    raise Rt2Sa3Error("SelfUnsupported", seg[0][2],
                                      "typed self")
                if idx != 0:
                    raise Rt2Sa3Error("SelfUnsupported", seg[0][2],
                                      "self must be first")
                continue
            if seg[0][0] == "ID" and seg[0][1] == "ref":
                raise Rt2Sa3Error("RefUnsupported", seg[0][2], "ref")
            k = 1 if seg[0][0] == "ID" and seg[0][1] == "mut" \
                and len(seg) > 1 else 0
            if seg[k][0] == "ID" and k + 1 < len(seg) and \
                    seg[k + 1][0] == ":":
                params.append((seg[k][1],
                               tuple(x[1] for x in seg[k + 2:]),
                               seg[k][2]))
            elif k:
                raise Rt2Sa3Error("Expected", seg[0][2],
                                  "param name after mut")
            elif seg[0][0] in ("(", "["):
                raise Rt2Sa3Error("ParamPatternUnsupported",
                                  seg[0][2], name_tok[1])
            else:
                # unnamed param: only a trait required signature
                params.append((None, tuple(vals), seg[0][2]))
        j = close + 1
        ret = ()
        if toks[j][0] == "->":
            a, depth = j + 1, 0
            j = a
            while j < len(toks):
                k = toks[j][0]
                if k in ("(", "[", "<"):
                    depth += 1
                elif k in (")", "]", ">"):
                    depth -= 1
                elif k == ">>":
                    depth -= 2
                elif depth == 0 and k in ("{", ";", "EOF"):
                    break
                elif depth == 0 and k == "ID" and toks[j][1] == "where":
                    raise Rt2Sa3Error("WhereUnsupported", toks[j][2],
                                      name_tok[1] + " where ...")
                j += 1
            ret = tuple(x[1] for x in toks[a:j])
        if toks[j][0] == "ID" and toks[j][1] == "where":
            raise Rt2Sa3Error("WhereUnsupported", toks[j][2],
                              name_tok[1] + " where ...")
        if toks[j][0] not in ("{", ";"):
            raise Rt2Sa3Error("Expected", toks[j][2],
                              f"{{ or ; got {toks[j][1]!r}")
        return {"name": name_tok[1], "line": name_tok[2],
                "self_kind": self_kind, "params": params,
                "ret": ret, "term": toks[j][0], "index": fn_idx,
                "open_idx": close - (close - (fn_idx + 2)),
                "end_idx": self._span_end(j) if toks[j][0] == "{"
                else j + 1}

    def _resolve_alias(self, name):
        seen = set()
        while name in self.aliases and name not in seen:
            seen.add(name); name = self.aliases[name]
        return name

    def _ref_kind_of_vals(self, vals, struct_name=None):
        """Reference param kind from type token values, or
        None. Classification only; ty() in fn_item is the loud
        checker for malformed/container forms."""
        vals = list(vals)
        if not vals or vals[0] != "&":
            return None
        rest, mut = vals[1:], False
        if rest and rest[0] == "mut":
            mut, rest = True, rest[1:]
        if len(rest) != 1:
            return None
        head = self._resolve_alias(rest[0])
        if head in ("str", "String"):
            return None if mut else ("string", "str")
        if head == "Self" and struct_name is not None:
            return ("refmutstruct" if mut else "refstruct",
                    struct_name)
        if head in self.structs:
            return ("refmutstruct" if mut else "refstruct",
                    head)
        if head in TYPES:
            return ("refmut" if mut else "ref", TYPES[head])
        return ("refmut" if mut else "ref", "i64")

    def validate_trait_type(self, vals, line, is_return=False,
                            slot=False):
        """A trait method param/return type must be lowerable by
        the existing fn_item machinery; dyn/bound/assoc forms get
        their own loud names instead of a generic mismatch."""
        vals = list(vals)
        if not vals or vals == ["(", ")"]:
            if slot or not is_return:
                raise Rt2Sa3Error("TypeUnsupported", line, "()")
            return
        if "dyn" in vals:
            raise Rt2Sa3Error("DynUnsupported", line, "dyn Trait")
        if self._nested_kind_of_vals(vals) is not None:
            raise Rt2Sa3Error(
                "NestedTraitUnsupported", line,
                "nested container in a trait signature")
        if vals[0] in ("&", "&&"):
            # &str / &String flat copy, param or return;
            # &T/&mut T/&P/&mut P params (fam-borrow); &[i64]
            # slice param only (fam-cont-b); reference return
            # and container/nested refs stay loud
            if vals[0] == "&&" or \
                    (len(vals) > 1 and vals[1] == "&"):
                raise Rt2Sa3Error("BorrowNestedUnsupported",
                                  line, "&&T")
            if vals[0] == "&" and len(vals) >= 2 and \
                    vals[1] == "[":
                if vals != ["&", "[", "i64", "]"]:
                    raise Rt2Sa3Error(
                        "SliceElemTypeUnsupported", line,
                        "&[" + " ".join(vals[2:-1]) +
                        "]: only &[i64] in this prototype")
                if is_return:
                    raise Rt2Sa3Error(
                        "SliceReturnUnsupported", line,
                        "&[i64] return not modelled")
                if slot:
                    raise Rt2Sa3Error(
                        "EnumPayloadTypeUnsupported", line,
                        "&[i64] payload slot")
                return
            if slot:
                raise Rt2Sa3Error(
                    "BorrowContainerUnsupported", line,
                    "reference in a container slot")
            if vals == ["&", "str"] or vals == ["&", "String"]:
                return
            if self._std_kind_of_vals(vals) in ("path",
                                                "duration"):
                if is_return:
                    raise Rt2Sa3Error(
                        "BorrowReturnUnsupported", line,
                        "&Path/&Duration trait return")
                return
            if vals[:2] == ["&", "mut"] and len(vals) == 3 and \
                    vals[2] in ("str", "String"):
                raise Rt2Sa3Error("BorrowUnsupported", line,
                                  "&mut String")
            if is_return:
                raise Rt2Sa3Error(
                    "BorrowReturnUnsupported", line,
                    "reference return")
            if len(vals) >= 2 and vals[-1] in (
                    "Vec", "Option", "Result") or \
                    any(v in self.payload_enums or
                        v in self.builtins for v in vals):
                raise Rt2Sa3Error(
                    "BorrowContainerUnsupported", line,
                    "container reference")
            if self._ref_kind_of_vals(vals, "Self") is not None:
                return
            raise Rt2Sa3Error("BorrowUnsupported", line, vals[0])
        if vals[0] == "*":
            raise Rt2Sa3Error("DerefUnsupported", line, "*T")
        if vals[0] == "<":
            raise Rt2Sa3Error("GenericUnsupported", line,
                              "<... as ...>::")
        if "::" in vals:
            if "Self" in vals:
                raise Rt2Sa3Error("TraitAssocTypeUnsupported", line,
                                  "Self::Item")
            # std::vec::Vec<i64> path form (fam-vec), param or
            # return; other paths stay loud
            if not slot and self.vec_builtin and \
                    len(vals) >= 4 and vals[-4] == "Vec" and \
                    vals[-3] == "<" and vals[-2] in TYPES and \
                    vals[-1] == ">" and \
                    vals[:-4] in (["std", "::", "vec", "::"],
                                   ["alloc", "::", "vec", "::"],
                                   ["vec", "::"]):
                return
            # std flat-kind path forms (fam-cont-a/fam-std):
            # std::collections::HashMap<..>/BTreeMap<..>/
            # VecDeque<..>, std::time::Duration,
            # std::path::PathBuf
            if not slot and \
                    self._std_kind_of_vals(vals) is not None:
                return
            # std::collections::HashMap<i64, i64> /
            # HashSet<i64> path form (fam-cont-a)
            if not slot and (
                    (vals[-6:] == ["HashMap", "<", "i64", ",",
                                   "i64", ">"] or
                     vals[-4:] == ["HashSet", "<", "i64", ">"])
                    and vals[:4] in (["std", "::", "collections",
                                      "::"],
                                     ["collections", "::"])):
                _head = "HashMap" if "HashMap" in vals \
                    else "HashSet"
                if self.cont_builtin[_head]:
                    return
            # batch8 fam-fs: std::io::Result<scalar> /
            # io::Error / io::ErrorKind trait param/return;
            # std::fs types loud FsUnsupported (no real IO)
            _segs = [v for v in vals if v != "::"]
            if _segs[:2] == ["std", "fs"] or \
                    _segs[:1] == ["fs"]:
                raise Rt2Sa3Error(
                    "FsUnsupported", line,
                    "::".join(_segs) + ": no real file IO "
                    "in SA run (verified libc externs unknown, "
                    "fd_* constant stubs)")
            if not slot and (
                    _segs in (["std", "io", "Error"],
                              ["io", "Error"],
                              ["std", "io", "ErrorKind"],
                              ["io", "ErrorKind"]) or
                    (len(_segs) >= 4 and
                     _segs[:3] in (["std", "io", "Result"],
                                   ["io", "Result", _segs[2]])
                     and "Result" in _segs and "io" in _segs
                     and _segs[-1] == ">"
                     and all(v in TYPES or v in ("(", ")")
                             for v in _segs[_segs.index("Result")
                                            + 2:-1]))):
                return
            raise Rt2Sa3Error("PathUnsupported", line,
                              "::".join(vals))
        if vals[0] == "impl":
            if len(vals) > 1 and vals[1] in ("Fn", "FnMut", "FnOnce"):
                raise Rt2Sa3Error("ClosureParamUnsupported", line,
                                  "closure param of trait method")
            raise Rt2Sa3Error("ImplTraitUnsupported", line,
                              "impl Trait")
        if vals[0] == "fn":
            raise Rt2Sa3Error(
                "ClosureReturnUnsupported" if is_return
                else "ClosureParamUnsupported", line,
                "closure type in trait method")
        if vals[0] == "(":
            if not is_return or slot:
                raise Rt2Sa3Error("TupleParamUnsupported", line,
                                  "tuple")
            # aggregate return via fam-ret; scalar/enum elems
            # only, as ty() enforces for inherent methods
            inner, depth, parts, start = vals[1:-1], 0, [], 0
            for i, v in enumerate(inner):
                if v in ("<", "(", "["):
                    depth += 1
                elif v in (">", ")", "]", ">>"):
                    depth -= 2 if v == ">>" else 1
                elif v == "," and depth == 0:
                    parts.append(inner[start:i]); start = i + 1
            parts.append(inner[start:])
            if len(parts) < 2:
                raise Rt2Sa3Error("TupleArityUnsupported", line)
            for part in parts:
                if len(part) != 1 or \
                        self._resolve_alias(part[0]) not in TYPES \
                        and (self._resolve_alias(part[0]) \
                             not in self.enums or
                             self._resolve_alias(part[0]) \
                             in self.payload_enums):
                    raise Rt2Sa3Error(
                        "TupleElemTypeUnsupported", line,
                        " ".join(part))
            return
        if vals[0] == "[":
            if len(vals) == 3 and vals[2] == "]":
                raise Rt2Sa3Error(
                    "SliceTypeUnsupported", line,
                    "bare [i64] is unsized; use &[i64]")
            if not is_return or slot:
                raise Rt2Sa3Error("ArrayParamUnsupported", line,
                                  "array")
            if len(vals) != 5 or vals[2] != ";" or \
                    not vals[3].isdigit() or vals[4] != "]":
                raise Rt2Sa3Error("TypeUnsupported", line,
                                  " ".join(vals))
            if self._resolve_alias(vals[1]) not in TYPES and \
                    (self._resolve_alias(vals[1]) not in self.enums
                     or self._resolve_alias(vals[1])
                     in self.payload_enums):
                raise Rt2Sa3Error("ArrayElemTypeUnsupported", line,
                                  vals[1])
            return
        head = self._resolve_alias(vals[0])
        if len(vals) > 1 and vals[1] == "<":
            if vals[0] in CONT_PREFIX.values() and \
                    self.cont_builtin[vals[0]]:
                # HashMap<i64, i64> / HashSet<i64> param by
                # value; return registers the kind and stays
                # loud at impl/call sites like Vec
                if slot:
                    raise Rt2Sa3Error(
                        "EnumPayloadTypeUnsupported", line,
                        vals[0] + "<...>")
                if self._std_kind_of_vals(vals) is None:
                    # name the first non-i64 arg position
                    inner = vals[2:-1] if vals[-1] == ">" \
                        else vals[2:]
                    parts, depth, start = [], 0, 0
                    for i2, v2 in enumerate(inner):
                        if v2 in ("<", "(", "["):
                            depth += 1
                        elif v2 in (">", ")", "]", ">>"):
                            depth -= 2 if v2 == ">>" else 1
                        elif v2 == "," and depth == 0:
                            parts.append(inner[start:i2])
                            start = i2 + 1
                    parts.append(inner[start:])
                    for idx, part in enumerate(parts):
                        ok_part = part == ["i64"] or (
                            vals[0] == "BTreeMap" and idx == 0
                            and part == ["String"]) or (
                            vals[0] == "VecDeque" and idx == 0
                            and len(part) == 1
                            and part[0] in TYPES)
                        if not ok_part:
                            nm = vals[0] + (
                                "KeyTypeUnsupported"
                                if idx == 0 and vals[0] in
                                ("HashMap", "BTreeMap") else
                                "ValueTypeUnsupported"
                                if vals[0] in ("HashMap",
                                               "BTreeMap")
                                else "ElemTypeUnsupported")
                            raise Rt2Sa3Error(
                                nm, line,
                                vals[0] + "<" +
                                " ".join(part) +
                                "...>: not modelled in this "
                                "prototype")
                    raise Rt2Sa3Error(
                        vals[0] + "TypeUnsupported", line,
                        " ".join(vals) +
                        " (hasher arg not modelled)")
                return
            if self.vec_builtin and vals[0] == "Vec":
                # Vec<i64> param by value; Vec return registers
                # ("vec", "i64") and stays loud at impl/call
                # sites exactly like an inherent impl method
                if slot:
                    raise Rt2Sa3Error(
                        "EnumPayloadTypeUnsupported", line,
                        vals[0] + "<...>")
                if len(vals) != 4 or vals[2] not in TYPES or \
                        vals[3] != ">":
                    raise Rt2Sa3Error(
                        "VecElemTypeUnsupported", line,
                        "Vec<" + " ".join(vals[2:-1]) +
                        ">: only scalar-element Vec<T> in "
                        "this prototype")
                return
            if head not in self.builtins:
                raise Rt2Sa3Error("GenericUnsupported", line,
                                  vals[0] + "<...>")
            if slot:
                raise Rt2Sa3Error("EnumPayloadTypeUnsupported",
                                  line, vals[0] + "<...>")
            # Option/Result return via fam-ret aggregate ABI
            # inner slots: scalar/enum only, one level
            inner = vals[2:-1] if vals[-1] == ">" else vals[2:]
            depth, parts, start = 0, [], 0
            for i, v in enumerate(inner):
                if v in ("<", "(", "["):
                    depth += 1
                elif v in (">", ")", "]", ">>"):
                    depth -= 2 if v == ">>" else 1
                elif v == "," and depth == 0:
                    parts.append(inner[start:i]); start = i + 1
            parts.append(inner[start:])
            for part in parts:
                self.validate_trait_type(part, line, slot=True)
            return
        if len(vals) != 1:
            raise Rt2Sa3Error("TypeUnsupported", line,
                              " ".join(vals))
        if head == "Self" or head in self.structs:
            if slot:
                raise Rt2Sa3Error("EnumPayloadTypeUnsupported",
                                  line, vals[0])
            # struct/Self return via fam-ret aggregate ABI
            return
        if head in self.payload_enums or head in self.builtins:
            if head in self.builtins:
                raise Rt2Sa3Error("GenericUnsupported", line,
                                  vals[0] + " needs <...>")
            if slot:
                raise Rt2Sa3Error("EnumPayloadTypeUnsupported",
                                  line, vals[0])
            # payload-enum return via fam-ret aggregate ABI
            return
        if vals[0] in ("Duration", "PathBuf") and \
                self.cont_builtin[vals[0]]:
            if slot:
                raise Rt2Sa3Error("EnumPayloadTypeUnsupported",
                                  line, vals[0])
            return
        if vals[0] == "Path" and self.cont_builtin["Path"]:
            raise Rt2Sa3Error("PathTypeUnsupported", line,
                              "bare Path is unsized; use &Path "
                              "or PathBuf")
        if head == "String":
            if slot:
                raise Rt2Sa3Error("EnumPayloadTypeUnsupported",
                                  line, vals[0])
            return
        if head == "str":
            raise Rt2Sa3Error("StringTypeUnsupported", line,
                              "bare str is unsized; use &str")
        if head in TYPES or head in self.enums:
            if slot and head in self.payload_enums:
                raise Rt2Sa3Error("EnumPayloadTypeUnsupported",
                                  line, vals[0])
            return
        if head in ("f32", "f64"):
            if slot:
                raise Rt2Sa3Error("EnumPayloadTypeUnsupported",
                                  line, vals[0])
            return
        if head in self.traits:
            raise Rt2Sa3Error("TraitTypeUnsupported", line,
                              head + " as a type (dyn/impl bound "
                              "not modelled)")
        if vals[0] in REJECT_KW:
            raise Rt2Sa3Error(REJECT_KW[vals[0]], line, vals[0])
        raise Rt2Sa3Error("TypeUnsupported", line, vals[0])

    def _norm_type(self, vals, struct_name):
        if tuple(vals) == ("(", ")"):
            return ()
        out = []
        for v in vals:
            v = self._resolve_alias(v)
            if struct_name and v == struct_name:
                v = "Self"
            out.append(v)
        return tuple(out)

    def _sig_key(self, sig, struct_name):
        return (sig["self_kind"],
                tuple(self._norm_type(t, struct_name)
                      for _n, t, _l in sig["params"]),
                self._norm_type(sig["ret"], struct_name))

    def _ret_kind_of_vals(self, vals, struct_name):
        """Aggregate return kind of a trait method return type
        (token values), mirroring ret_kind_at for inherent
        methods: the unified fam-ret ABI kind or None. `Self`
        resolves against the implementing struct (the dummy
        struct while checking a default body)."""
        vals = list(vals)
        if not vals or vals == ["(", ")"]:
            return None
        if vals[0] == "(":
            depth, commas = 0, 0
            for v in vals:
                if v in ("(", "[", "<"):
                    depth += 1
                elif v in (")", "]", ">"):
                    depth -= 1
                elif v == ">>":
                    depth -= 2
                elif v == "," and depth == 1:
                    commas += 1
            return "tuple", commas + 1
        if vals[0] == "&":
            if len(vals) == 2 and vals[1] in ("str", "String"):
                return "string", "str"
            if vals == ["&", "[", "i64", "]"]:
                return "slice", "i64"
            sk = self._std_kind_of_vals(vals)
            if sk is not None:
                return sk, "i64"
            return None
        if vals[0] == "[":
            if len(vals) == 5 and vals[2] == ";" and \
                    vals[3].isdigit():
                return "array", int(vals[3])
            return None
        if self.vec_builtin and len(vals) >= 4 and \
                vals[-4] == "Vec" and vals[-3] == "<" and \
                vals[-2] in TYPES and vals[-1] == ">" and \
                vals[:-4] in ([], ["std", "::", "vec", "::"],
                               ["alloc", "::", "vec", "::"],
                               ["vec", "::"]):
            return "vec", "i64"
        sk = self._std_kind_of_vals(vals)
        if sk is not None:
            return sk, "i64"
        nk = self._nested_kind_of_vals(vals)
        if nk is not None:
            return nk
        if vals[:6] == ["std", "::", "io", "::", "Result", "<"] \
                or vals[:4] == ["io", "::", "Result", "<"]:
            return "payload", "IoResult"
        name = vals[0]
        if name == "Self" and struct_name is not None:
            return "struct", struct_name
        name = self._resolve_alias(name)
        if name in self.structs:
            return "struct", name
        if name in self.payload_enums or name in self.builtins:
            return "payload", name
        if name == "String":
            return "string", "String"
        if name == "str":
            return "string", "str"
        return None

    def _classify_type(self, vals, struct_name):
        """call_args kind tuple for a trait method param type."""
        vals = list(vals)
        if not vals:
            return ("scalar",)
        sk = self._std_kind_of_vals(vals)
        if sk is not None:
            return (sk, "i64")
        rk = self._ref_kind_of_vals(vals, struct_name)
        if rk is not None:
            return rk
        if vals[0] == "&" and len(vals) == 2 and \
                vals[1] in ("str", "String"):
            return ("string", "str")
        if vals == ["&", "[", "i64", "]"]:
            return ("slice", "i64")
        head = self._resolve_alias(vals[0])
        if head in ("f32", "f64") and len(vals) == 1:
            return ("float", head)
        if head == "Self":
            return ("struct", struct_name)
        if head == "String":
            return ("string", "String")
        if head == "str":
            return ("string", "str")
        if head in self.structs:
            return ("struct", head)
        nk = self._nested_kind_of_vals(vals)
        if nk is not None:
            return nk
        if self.vec_builtin and len(vals) >= 4 and \
                vals[-4] == "Vec" and vals[-3] == "<" and \
                vals[-2] in TYPES and vals[-1] == ">":
            return ("vec", "i64")
        # std flat kinds already classified above
        if head in self.payload_enums or head in self.builtins:
            return ("payload", head)
        if head == "fn" or (head == "impl" and len(vals) > 1 and
                            vals[1] in ("Fn", "FnMut", "FnOnce")):
            inner = vals[vals.index("(") + 1:] \
                if "(" in vals else []
            depth, arity = 0, 0
            for v in inner:
                if v in ("(", "[", "<"):
                    depth += 1
                elif v in (")", "]", ">"):
                    if depth == 0:
                        break
                    depth -= 1
                elif v == "," and depth == 0:
                    arity += 1
            has = any(v not in (")", ",") for v in inner)
            return ("closure", arity + 1 if has else 0)
        if vals[0] == "(":
            rk = self._ret_kind_of_vals(vals, struct_name)
            return ("tuple", rk[1] if rk else 0)
        if vals[0] == "[":
            rk = self._ret_kind_of_vals(vals, struct_name)
            return ("array", rk[1] if rk else 0)
        return ("scalar",)

    def _trait_mangled(self, trait, struct_name, method):
        base = f"__rt_trait_{trait}_{struct_name}_{method}"
        cand, k = base, 1
        while cand in self.all_ids:
            k += 1; cand = f"{base}_{k}"
        return cand

    def register_method(self, struct_name, method, info, origin):
        """Insert into the shared methods registry. Inherent wins
        over trait (Rust resolution); two traits offering the
        same name mark the entry ambiguous for p.m() while
        Trait::m(p) still resolves via trait_impls."""
        info = dict(info); info["origin"] = origin
        key = (struct_name, method)
        existing = self.methods.get(key)
        if existing is None:
            self.methods[key] = info
            return info
        if existing.get("ambiguous"):
            if origin == "inherent":
                self.methods[key] = info
            elif origin not in existing["ambiguous"]:
                existing["ambiguous"].append(origin)
            return self.methods[key]
        if existing["origin"] == "inherent" and origin != "inherent":
            return existing
        if origin == "inherent" and existing["origin"] != "inherent":
            self.methods[key] = info
            return info
        if origin == existing["origin"]:
            raise Rt2Sa3Error("MethodRedefinition", info["line"],
                              f"{struct_name}::{method}")
        amb = dict(existing)
        amb["ambiguous"] = [existing["origin"], origin]
        self.methods[key] = amb
        return amb

    def prescan_traits(self):
        """Collect trait declarations before items/impls so a
        trait may be used before its declaration. `trait` is a
        keyword: any occurrence is a declaration attempt."""
        toks, i, depth = self.toks, 0, 0
        while toks[i][0] != "EOF":
            t = toks[i]
            if t[0] == "ID" and t[1] == "trait":
                if depth > 0:
                    raise Rt2Sa3Error("TraitNestedUnsupported", t[2])
                name_tok = toks[i + 1]
                if name_tok[0] != "ID":
                    raise Rt2Sa3Error("Expected", name_tok[2],
                                      "trait name")
                name = name_tok[1]
                if name in self.traits or name in self.structs or \
                        name in self.enums or name in self.aliases \
                        or name in TYPES or name in self.builtins:
                    raise Rt2Sa3Error("TraitRedefinition",
                                      name_tok[2], name)
                j = i + 2
                if toks[j][0] == "<":
                    raise Rt2Sa3Error("TraitGenericUnsupported",
                                      toks[j][2], name + "<...>")
                if toks[j][0] == ":":
                    raise Rt2Sa3Error(
                        "TraitBoundUnsupported", toks[j][2],
                        name + ": supertrait bound")
                if toks[j][0] == "ID" and toks[j][1] == "where":
                    raise Rt2Sa3Error("WhereUnsupported", toks[j][2],
                                      name + " where ...")
                if toks[j][0] != "{":
                    raise Rt2Sa3Error("Expected", toks[j][2],
                                      f"{{ got {toks[j][1]!r}")
                body_end = self._span_end(j)
                methods, order = {}, []
                k = j + 1
                while k < body_end - 1:
                    # pub / pub(crate) / #[attr] prefixes
                    while True:
                        if toks[k][0] == "ID" and toks[k][1] == "pub":
                            k += 1
                            if toks[k][0] == "(":
                                k = self._span_end(k)
                            continue
                        if toks[k][0] == "#":
                            k = self._span_end(k + 1)
                            continue
                        break
                    if k >= body_end - 1:
                        break
                    it = toks[k]
                    if it[0] == "ID" and it[1] == "type":
                        raise Rt2Sa3Error(
                            "TraitAssocTypeUnsupported", it[2],
                            name + "::type")
                    if it[0] == "ID" and it[1] == "const":
                        raise Rt2Sa3Error(
                            "TraitConstFnUnsupported"
                            if toks[k + 1][1] == "fn"
                            else "TraitAssocConstUnsupported",
                            it[2], name + "::const")
                    if it[0] == "ID" and it[1] in REJECT_KW:
                        raise Rt2Sa3Error(REJECT_KW[it[1]], it[2],
                                          it[1])
                    if not (it[0] == "ID" and it[1] == "fn"):
                        raise Rt2Sa3Error("TraitItemUnsupported",
                                          it[2], repr(it[1]))
                    sig = self.fn_sig_at(k)
                    for pname, pty, pline in sig["params"]:
                        self.validate_trait_type(pty, pline)
                        if sig["term"] == "{" and pname is None:
                            raise Rt2Sa3Error(
                                "TraitParamUnsupported", pline,
                                sig["name"] + ": default method "
                                "params must be named")
                    self.validate_trait_type(sig["ret"], sig["line"],
                                             is_return=True)
                    if sig["name"] in methods:
                        raise Rt2Sa3Error("TraitDuplicateMethod",
                                          sig["line"],
                                          f"{name}::{sig['name']}")
                    methods[sig["name"]] = {
                        "sig": sig, "required": sig["term"] == ";",
                        "index": k, "line": sig["line"]}
                    order.append(sig["name"])
                    k = sig["end_idx"]
                self.traits[name] = {"methods": methods,
                                     "order": order, "line": t[2]}
                i = body_end
                continue
            if t[0] == "{":
                depth += 1
            elif t[0] == "}":
                depth -= 1
            i += 1

    def validate_trait_impls(self):
        """After prescan: unknown trait/struct, extra/mismatched/
        missing methods are loud; unoverridden defaults register
        into the shared methods registry for generation."""
        for (trait, struct_name), impl in self.trait_impls.items():
            if trait not in self.traits:
                raise Rt2Sa3Error("TraitUnknown", impl["line"], trait)
            if struct_name not in self.structs:
                raise Rt2Sa3Error(
                    "TraitImplUnsupported", impl["line"],
                    f"impl {trait} for {struct_name}: not a "
                    "known struct")
            tinfo = self.traits[trait]
            for mname, info in list(impl["methods"].items()):
                if mname not in tinfo["methods"]:
                    raise Rt2Sa3Error("TraitUnknownMethod",
                                      info["line"],
                                      f"{trait}::{mname}")
                want = self._sig_key(
                    tinfo["methods"][mname]["sig"], struct_name)
                got = self._sig_key(info["fsig"], struct_name)
                if any(p[0] is None for p in info["fsig"]["params"]):
                    raise Rt2Sa3Error("TraitParamUnsupported",
                                      info["line"],
                                      mname + ": impl params "
                                      "must be named")
                if want != got:
                    raise Rt2Sa3Error(
                        "TraitMethodSignatureMismatch", info["line"],
                        f"{trait}::{mname} for {struct_name}: "
                        f"trait {want} vs impl {got}")
            for mname in tinfo["order"]:
                tmethod = tinfo["methods"][mname]
                if mname in impl["methods"]:
                    continue
                if tmethod["required"]:
                    raise Rt2Sa3Error(
                        "TraitMissingMethod", impl["line"],
                        f"impl {trait} for {struct_name}: "
                        f"missing {mname}")
                sig = tmethod["sig"]
                info = {
                    "mangled": self._trait_mangled(
                        trait, struct_name, mname),
                    "arity": len(sig["params"]),
                    "self_kind": sig["self_kind"],
                    "ret": (rk := self._ret_kind_of_vals(
                        sig["ret"], struct_name)),
                    "float_ret": self.float_ret_of_vals(
                        sig["ret"]),
                    "ret_payload": rk[1]
                    if rk is not None and rk[0] == "payload"
                    and rk[1] in self.builtins else None,
                    "sig": [self._classify_type(t, struct_name)
                            for _n, t, _l in sig["params"]],
                    "line": tmethod["line"], "default": True,
                    "index": tmethod["index"]}
                impl["methods"][mname] = info
                self.register_method(struct_name, mname, info, trait)

    def check_trait_defaults(self):
        """Generate each default body once against a synthetic
        dummy struct (required methods stubbed) so overridden /
        never-implemented defaults are still checked, and field
        access in a default is loud. Dead code in the output."""
        for trait, tinfo in self.traits.items():
            defaults = [m for m in tinfo["order"]
                        if not tinfo["methods"][m]["required"]]
            if not defaults:
                continue
            dummy = f"__rt_traitcheck_{trait}"
            k = 1
            while dummy in self.all_ids or dummy in self.structs:
                k += 1; dummy = f"__rt_traitcheck_{trait}_{k}"
            self.structs[dummy] = [("__rt_dummy_f", "i64")]
            self.decl_out.append(
                f"struct {dummy} {{ __rt_dummy_f: i64 }}")
            for mname in tinfo["order"]:
                tmethod = tinfo["methods"][mname]
                sig = tmethod["sig"]
                kinds = [self._classify_type(t, dummy)
                         for _n, t, _l in sig["params"]]
                mangled = self._trait_mangled(trait, dummy, mname)
                rk = self._ret_kind_of_vals(sig["ret"], dummy)
                self.methods[(dummy, mname)] = {
                    "mangled": mangled, "arity": len(kinds),
                    "self_kind": sig["self_kind"], "sig": kinds,
                    "ret": rk,
                    "ret_payload": rk[1]
                    if rk is not None and rk[0] == "payload"
                    and rk[1] in self.builtins else None,
                    "line": tmethod["line"], "origin": trait}
                if tmethod["required"]:
                    # stub must match the unified call ABI the
                    # default body emits: flattened self/param
                    # slots (string/vec included) plus the
                    # hidden out ptr for aggregate returns
                    slots = 1 if sig["self_kind"] == "refmut" \
                        else len(self.structs[dummy]) \
                        if sig["self_kind"] else 0
                    for kind in kinds:
                        if kind[0] in self.AGG_KINDS or \
                                kind[0] == "vec":
                            slots += self.agg_slot_count(kind)
                        elif kind[0] == "refstruct":
                            slots += len(
                                self.structs[kind[1]])
                        else:
                            slots += 1
                    ps = [f"__rt_tp{i}: i64" for i in range(slots)]
                    body = []
                    if rk is not None and \
                            self.agg_slot_count(rk) > 1:
                        ps.append("__rt_out: ptr")
                        body += [
                            f" store __rt_out+{i * 8}, 0 as i64"
                            for i in range(
                                self.agg_slot_count(rk) - 1)]
                    self.out.append(
                        f"@{mangled}({', '.join(ps)}) -> i64:")
                    self.out += body
                    self.out.append(" return 0")
                    self.out.append("")
            for mname in defaults:
                saved = self.i
                self.i = tinfo["methods"][mname]["index"]
                self.fn_item(
                    name_override=self.methods[(dummy, mname)]
                    ["mangled"],
                    impl_struct=dummy)
                self.i = saved

    def prescan_generics_impls(self):
        """Register generic scalar fns and impl methods so calls
        before their definitions resolve. Bodies are parsed at
        item()/program-end, where rejects fire loudly."""
        toks, depth, i = self.toks, 0, 0
        while i < len(toks):
            t = toks[i]
            if t[0] == "{": depth += 1; i += 1; continue
            if t[0] == "}": depth -= 1; i += 1; continue
            if depth == 0 and t[0] == "ID" and t[1] == "fn" and \
                    toks[i+1][0] == "ID" and toks[i+2][0] == "<":
                name = toks[i+1][1]
                params, j = [], i + 3
                while toks[j][0] != ">":
                    if toks[j][0] == "ID" and toks[j][1] == "const":
                        raise Rt2Sa3Error("ConstGenericUnsupported",
                                          toks[j][2], name)
                    if toks[j][0] != "ID":
                        raise Rt2Sa3Error("GenericUnsupported",
                                          toks[j][2], name)
                    params.append(toks[j][1]); j += 1
                    if toks[j][0] == ":":
                        raise Rt2Sa3Error("GenericBoundUnsupported",
                                          toks[j][2],
                                          f"{name}<{params[-1]}: ...>")
                    if toks[j][0] == ",": j += 1
                if toks[j+1][0] != "(":
                    raise Rt2Sa3Error("GenericUnsupported",
                                      toks[j][2], name)
                arity, close = self._arity_at(j + 1)
                mangled = f"__rt_mono_{name}"
                k = 1
                while mangled in self.all_ids:
                    k += 1; mangled = f"__rt_mono_{name}_{k}"
                self.generic_fns[name] = {
                    "params": params, "index": i, "arity": arity,
                    "mangled": mangled,
                    "ret": (rk := self.ret_kind_at(close + 1)),
                    "float_ret": self.float_ret_at(close + 1),
                    "ret_payload": rk[1] if rk is not None and
                    rk[0] == "payload" and
                    rk[1] in self.builtins else None,
                    "sig": self.param_kinds_at(j + 1)}
                i = j
            elif depth == 0 and t[0] == "ID" and t[1] == "impl" and \
                    toks[i+1][0] == "ID" and toks[i+2][0] == "{":
                sname, j, d = toks[i+1][1], i + 3, 1
                while j < len(toks) and d > 0:
                    if toks[j][0] == "{": d += 1
                    elif toks[j][0] == "}": d -= 1
                    elif d == 1 and toks[j][0] == "ID" and \
                            toks[j][1] == "fn" and \
                            toks[j+1][0] == "ID" and \
                            toks[j+2][0] == "(":
                        mname = toks[j+1][1]
                        arity, close = self._arity_at(j + 2)
                        # self kind from first param tokens
                        inner = toks[j+3:close]
                        self_kind = None
                        if inner:
                            first = [x[1] for x in inner
                                     if x[0] == "ID"][:3]
                            if "self" in first:
                                if inner[0][0] == "&":
                                    self_kind = "refmut" if \
                                        "mut" in first else "ref"
                                else:
                                    self_kind = "value"
                                arity -= 1
                        mangled = f"__rt_impl_{sname}_{mname}"
                        k = 1
                        while mangled in self.all_ids:
                            k += 1
                            mangled = f"__rt_impl_{sname}_{mname}_{k}"
                        self.register_method(sname, mname, {
                            "mangled": mangled, "arity": arity,
                            "self_kind": self_kind,
                            "ret": (rk := self.ret_kind_at(
                                close + 1, sname)),
                            "float_ret": self.float_ret_at(
                                close + 1),
                            "ret_payload": rk[1]
                            if rk is not None and
                            rk[0] == "payload" and
                            rk[1] in self.builtins else None,
                            "line": toks[j][2], "index": j,
                            "sig": self.param_kinds_at(j + 2, sname)},
                            "inherent")
                        j = close
                    j += 1
                i = j - 1
            elif depth == 0 and t[0] == "ID" and t[1] == "impl" and \
                    toks[i+1][0] == "ID" and \
                    toks[i+2][0] == "ID" and toks[i+2][1] == "for" \
                    and toks[i+3][0] == "ID" and toks[i+4][0] == "{":
                trait = toks[i+1][1]
                sname = self._resolve_alias(toks[i+3][1])
                if (trait, sname) in self.trait_impls:
                    raise Rt2Sa3Error("TraitImplDuplicate", t[2],
                                      f"impl {trait} for {sname}")
                impl = {"methods": {}, "line": t[2]}
                self.trait_impls[(trait, sname)] = impl
                j, d = i + 5, 1
                while j < len(toks) and d > 0:
                    if toks[j][0] == "{": d += 1
                    elif toks[j][0] == "}": d -= 1
                    elif d == 1 and toks[j][0] == "ID" and \
                            toks[j][1] in ("type", "const") and \
                            toks[j-1][0] in ("{", "}", ";"):
                        raise Rt2Sa3Error(
                            "TraitAssocTypeUnsupported"
                            if toks[j][1] == "type"
                            else "TraitConstFnUnsupported"
                            if toks[j+1][1] == "fn"
                            else "TraitAssocConstUnsupported",
                            toks[j][2], f"{trait}::{toks[j][1]}")
                    elif d == 1 and toks[j][0] == "ID" and \
                            toks[j][1] == "fn" and \
                            toks[j+1][0] == "ID" and \
                            toks[j+2][0] in ("(", "<"):
                        sig = self.fn_sig_at(j)
                        if sig["term"] != "{":
                            raise Rt2Sa3Error(
                                "TraitMethodBodyMissing", sig["line"],
                                f"{trait}::{sig['name']}")
                        if sig["name"] in impl["methods"]:
                            raise Rt2Sa3Error(
                                "TraitDuplicateMethod", sig["line"],
                                f"{trait}::{sig['name']} for "
                                f"{sname}")
                        info = {
                            "mangled": self._trait_mangled(
                                trait, sname, sig["name"]),
                            "arity": len(sig["params"]),
                            "self_kind": sig["self_kind"],
                            "ret": (rk := self._ret_kind_of_vals(
                                sig["ret"], sname)),
                            "float_ret": self.float_ret_of_vals(
                                sig["ret"]),
                            "ret_payload": rk[1]
                            if rk is not None
                            and rk[0] == "payload"
                            and rk[1] in self.builtins else None,
                            "sig": [self._classify_type(ty, sname)
                                    for _n, ty, _l
                                    in sig["params"]],
                            "line": sig["line"], "default": False,
                            "index": j}
                        # full sig for validation under "fsig";
                        # "sig" keeps call-site kinds
                        impl["methods"][sig["name"]] = dict(
                            info, fsig=sig)
                        if trait in self.traits and \
                                sname in self.structs:
                            self.register_method(
                                sname, sig["name"], info, trait)
                        j = sig["end_idx"] - 1
                    j += 1
                i = j - 1
            elif depth == 0 and t[0] == "ID" and t[1] == "impl" and \
                    (i == 0 or toks[i-1][0] in ("}", ";", "]", ")")
                     or (toks[i-1][0] == "ID"
                         and toks[i-1][1] == "pub")):
                # malformed impl header (generic/bound/where/dyn/
                # negative/qualified): name it here so the error
                # does not depend on item order. Valid inherent
                # and trait headers matched the branches above;
                # `impl Fn` in a param/return is not item-start.
                header, j = [], i + 1
                while j < len(toks) and toks[j][0] not in \
                        ("{", ";", "EOF") and j - i < 24:
                    header.append(toks[j]); j += 1
                vals = [x[1] for x in header]
                if toks[j][0] == "{" and (
                        "for" in vals or "where" in vals
                        or "<" in vals or "dyn" in vals
                        or "!" in vals or "&" in vals):
                    if "dyn" in vals:
                        raise Rt2Sa3Error("DynUnsupported", t[2],
                                          "impl dyn Trait")
                    if header and header[0][0] == "<":
                        raise Rt2Sa3Error("ImplGenericUnsupported",
                                          t[2], "impl<...>")
                    if "where" in vals:
                        raise Rt2Sa3Error("WhereUnsupported", t[2],
                                          "impl ... where ...")
                    if len(header) > 1 and header[1][0] == "<":
                        raise Rt2Sa3Error("TraitGenericUnsupported",
                                          t[2], vals[0] + "<...>")
                    raise Rt2Sa3Error("TraitImplUnsupported", t[2],
                                      "impl " + " ".join(vals))
            i += 1

    def _fn_arity_ret(self, tyseg, base_idx):
        """(arity, ret_kind) of a Fn(..) [-> T] type segment
        (classification only, mirrors _fn_trait_ty)."""
        ar, d, seen_paren, empty = 0, 0, False, False
        for pi, x in enumerate(tyseg):
            if x[0] == "(":
                if not seen_paren:
                    empty = pi + 1 < len(tyseg) and \
                        tyseg[pi + 1][0] == ")"
                d += 1; seen_paren = True
            elif x[0] == ")":
                d -= 1
                if d == 0: break
            elif x[0] == "," and d == 1:
                ar += 1
        cret, d = None, 0
        for pi, x in enumerate(tyseg):
            if x[0] in ("(", "[", "<"):
                d += 1
            elif x[0] in (")", "]", ">"):
                d -= 1
            elif x[0] == ">>":
                d -= 2
            elif x[0] == "->" and d == 0:
                cret = self.ret_kind_at(base_idx + pi)
                break
        return (0 if empty or not seen_paren else ar + 1), cret

    def param_kinds_at(self, open_idx, self_struct=None):
        """Classify fn params at token '(' index for call-site
        expansion: [(kind, ...)] skipping a self receiver.
        Classification only; fn_item's ty() is the loud checker."""
        toks = self.toks
        # split top-level commas inside the parens
        parts, depth, start, j = [], 0, open_idx + 1, open_idx
        while j < len(toks):
            k = toks[j][0]
            if k in ("(", "[", "<"):
                depth += 1
            elif k in (")", "]", ">"):
                depth -= 1
                if depth == 0:
                    if start < j:
                        parts.append((start, j))
                    break
            elif k == ">>":
                depth -= 2
            elif k == "<<" :
                depth += 2
            elif k == "," and depth == 1:
                parts.append((start, j)); start = j + 1
            j += 1
        kinds = []
        for a, b in parts:
            seg = toks[a:b]
            ids = [x[1] for x in seg if x[0] == "ID"]
            if "self" in ids and not any(x[0] == ":" for x in seg):
                continue  # receiver, expanded by method lowering
            colon = next((i for i, x in enumerate(seg)
                          if x[0] == ":"), None)
            if colon is None:
                kinds.append(("scalar",)); continue
            tyseg = seg[colon + 1:]
            sk = self._std_kind_of_vals([x[1] for x in tyseg])
            if sk is not None:
                kinds.append((sk, "i64"))
                continue
            rk = self._ref_kind_of_vals(
                [x[1] for x in tyseg], self_struct)
            if rk is not None:
                kinds.append(rk)
                continue
            if len(tyseg) >= 2 and tyseg[0][0] == "&" and \
                    tyseg[1][0] == "[":
                kinds.append(("slice", "i64")); continue
            # batch8 fam-dyn classification: &dyn Fn / impl
            # Trait / &dyn Trait / Vec<dyn Fn> / Box<dyn Fn>.
            # ty() in fn_item is the loud checker; this only
            # routes call-site specialisation.
            vals = [x[1] for x in tyseg]
            base_idx = a + colon + 1
            if vals[:2] == ["Vec", "<"] and "dyn" in vals and \
                    any(v in ("Fn", "FnMut", "FnOnce")
                        for v in vals):
                ar, cret = self._fn_arity_ret(tyseg, base_idx)
                kinds.append(("vecdynfn", ar, cret)); continue
            if vals[:2] == ["Box", "<"] and "dyn" in vals and \
                    any(v in ("Fn", "FnMut", "FnOnce")
                        for v in vals):
                ar, cret = self._fn_arity_ret(tyseg, base_idx)
                kinds.append(("boxdynfn", ar, cret)); continue
            _form, _rest = None, vals
            if _rest[:1] == ["&"]:
                _form, _rest = "ref", _rest[1:]
                if _rest[:1] == ["mut"]:
                    _form, _rest = "refmut", _rest[1:]
            if _rest[:1] == ["dyn"] and len(_rest) > 1:
                if _rest[1] in ("Fn", "FnMut", "FnOnce"):
                    ar, cret = self._fn_arity_ret(
                        tyseg, base_idx)
                    kinds.append(
                        ("closure", ar, cret)
                        if _form in ("ref", "refmut")
                        else ("dynfn", ar, cret))
                elif _form in ("ref", "refmut"):
                    kinds.append(("dyntrait", _rest[1], _form))
                else:
                    kinds.append(("dynbare", _rest[1]))
                continue
            if vals[:1] == ["impl"] and len(vals) > 1 and \
                    vals[1] not in ("Fn", "FnMut", "FnOnce"):
                kinds.append(("dyntrait", vals[1], "impl"))
                continue
            head = next((x[1] for x in tyseg if x[0] == "ID"), None)
            # alias resolve
            seen = set()
            while head in self.aliases and head not in seen:
                seen.add(head); head = self.aliases[head]
            if head == "String" and tyseg[0][0] != "&":
                kinds.append(("string", "String"))
            elif head in ("str", "String"):
                kinds.append(("string", "str"))
            elif head == "Self" and self_struct is not None:
                kinds.append(("struct", self_struct))
            elif head in self.structs:
                kinds.append(("struct", head))
            elif head in ("std", "io") and "io" in ids and \
                    "Result" in ids:
                kinds.append(("payload", "IoResult"))
            elif head == "Result" and "Result" in \
                    self.io_imports and not any(
                        x[0] == "," for x in tyseg):
                kinds.append(("payload", "IoResult"))
            elif head in CONT_PREFIX.values() or head in (
                    "std", "collections", "core", "time",
                    "path"):
                # near-miss std shape: ty() rejects loudly in
                # fn_item; classify scalar here only
                kinds.append(("scalar",))
            elif self._nested_kind_of_vals(
                    [x[1] for x in tyseg]) is not None:
                kinds.append(self._nested_kind_of_vals(
                    [x[1] for x in tyseg]))
            elif self.vec_builtin and \
                    head in ("Vec", "std", "alloc") and \
                    "Vec" in [x[1] for x in tyseg
                              if x[0] == "ID"]:
                kinds.append(("vec", "i64"))
            elif head in ("std", "io") and "io" in ids and \
                    "Result" in ids:
                kinds.append(("payload", "IoResult"))
            elif head == "Result" and "Result" in \
                    self.io_imports and not any(
                        x[0] == "," for x in tyseg):
                kinds.append(("payload", "IoResult"))
            elif head in self.payload_enums or head in self.builtins:
                kinds.append(("payload", head))
            elif head == "fn" or (head == "impl" and len(ids) > 1
                                  and any(x in ("Fn", "FnMut",
                                                "FnOnce")
                                          for x in ids)):
                ar, cret = self._fn_arity_ret(
                    tyseg, a + colon + 1)
                kinds.append(("closure", ar, cret))
            elif tyseg and tyseg[0][0] == "(":
                kinds.append(("tuple", 0))
            elif tyseg and tyseg[0][0] == "[":
                kinds.append(("array", 0))
            elif head in ("f32", "f64") and len(tyseg) == 1:
                kinds.append(("float", head))
            else:
                kinds.append(("scalar",))
        return kinds

    def register_builtins(self):
        # Option/Result prelude, unless the file shadows a variant
        # name or the type name with its own enum (then that
        # builtin stays off and its surface rejects as before).
        for ename, variants in (
                ("Option", {"None": (0, 0), "Some": (1, 1)}),
                ("Result", {"Ok": (0, 1), "Err": (1, 1)})):
            if ename in self.enums or ename in self.structs:
                continue
            if any(v in self.variant_of for v in variants):
                continue
            self.builtins[ename] = variants
            for v, (tag, _ar) in variants.items():
                self.variant_of[v] = (ename, tag)
        # Ordering prelude (batch8): Less=-1/Equal=0/Greater=1
        # as a plain enum, unless the file defines its own
        # Ordering type. A user variant named Less/Equal/Greater
        # keeps the bare name (variant_of not overwritten);
        # Ordering::Less and the std::cmp path still resolve.
        if "Ordering" not in self.enums and \
                "Ordering" not in self.structs and \
                "Ordering" not in self.aliases:
            self.enums["Ordering"] = dict(ORDERING_VALS)
            self.enum_order.append("Ordering")
            for v, val in ORDERING_VALS.items():
                self.variant_of.setdefault(v, ("Ordering", val))
            self.ordering_builtin = True
        # batch8 fam-fs: io::Result<T> payload builtin. Ok/Err
        # stay registered to plain Result in variant_of (bare
        # Ok(..) is a Result ctor); an io::Result context
        # re-reads the same ctor as IoResult (parse_payload_ctor
        # force_ename). Off if Result itself is shadowed, since
        # the ctor surface would be ambiguous.
        if "Result" in self.builtins:
            self.builtins["IoResult"] = {"Ok": (0, 1),
                                         "Err": (1, 1)}

    def prescan_io_imports(self):
        """use std::io::{Result, Error, ErrorKind}; / use
        std::io::Result; at top level: register imported names
        before fn signatures are classified (ret_kind_at /
        param_kinds_at read them). item() still validates the
        use itself (fs imports reject there)."""
        toks, depth, i = self.toks, 0, 0
        while i < len(toks):
            t = toks[i]
            if t[0] == "{":
                depth += 1
            elif t[0] == "}":
                depth -= 1
            elif depth == 0 and t[0] == "ID" and t[1] == "use":
                segs, j = [], i + 1
                while toks[j][0] == "ID":
                    segs.append(toks[j][1]); j += 1
                    if toks[j][0] == "::" and \
                            toks[j + 1][0] in ("ID", "{"):
                        j += 1
                        continue
                    break
                if segs in (["std", "io"], ["io"]) and \
                        toks[j][0] == "{":
                    j += 1
                    while toks[j][0] not in ("}", "EOF"):
                        if toks[j][0] == "ID" and \
                                toks[j][1] in ("Result", "Error",
                                               "ErrorKind"):
                            self.io_imports.add(toks[j][1])
                        j += 1
                elif segs[:2] == ["std", "io"] and \
                        len(segs) == 3 and segs[2] in (
                            "Result", "Error", "ErrorKind"):
                    self.io_imports.add(segs[2])
                elif segs[:1] == ["io"] and len(segs) == 2 and \
                        segs[1] in ("Result", "Error",
                                    "ErrorKind"):
                    self.io_imports.add(segs[1])
                i = j
            i += 1

    def program(self):
        self.prescan_io_imports()
        self.prescan_enums()
        self.prescan_structs()
        self.prescan_derives()
        self.prescan_aliases()
        self.register_builtins()
        if "Vec" in self.structs or "Vec" in self.enums or \
                "Vec" in self.aliases:
            self.vec_builtin = False
        for _cn in CONT_PREFIX.values():
            if _cn in self.structs or _cn in self.enums or \
                    _cn in self.aliases:
                self.cont_builtin[_cn] = False
        self.prescan_traits()
        self.prescan_generics_impls()
        self.validate_trait_impls()
        # pass 1: collect free fn signatures (arity), top level
        # only; impl methods / generic fns registered above.
        toks, depth = self.toks, 0
        for i in range(len(toks) - 2):
            if toks[i][0] == "{": depth += 1
            elif toks[i][0] == "}": depth -= 1
            elif depth == 0 and toks[i][0] == "ID" and \
                    toks[i][1] == "fn" and toks[i+1][0] == "ID" and \
                    toks[i+2][0] == "(":
                arity, close = self._arity_at(i + 2)
                self.fns[toks[i+1][1]] = arity
                self.fn_ret[toks[i+1][1]] = \
                    self.ret_kind_at(close + 1)
                fw = self.float_ret_at(close + 1)
                if fw is not None:
                    self.fn_float_ret[toks[i+1][1]] = fw
                sig = self.param_kinds_at(i + 2)
                self.fn_sigs[toks[i+1][1]] = sig
                if any(k[0] in ("closure", "dyntrait",
                                "boxdynfn") for k in sig):
                    self.closure_fns[toks[i+1][1]] = {
                        "index": i, "sig": sig, "arity": arity}
        # hoist enum decls first: sa3 registers variants/types
        # sequentially, so every fn header/body must come after.
        # Values are emitted explicitly (auto-inc already computed).
        for ename in self.enum_order:
            vs = ", ".join(f"{v} = {val}"
                           for v, val in self.enums[ename].items())
            self.out.append(f"enum {ename} {{ {vs} }}")
        if self.enum_order:
            self.out.append("")
        while self.peek()[0] != "EOF":
            self.item()
        # closure specialisations requested during item parsing
        # append their bodies to closure_out via fn_item; drain
        # until stable (a specialisation may request another)
        while self.closure_out:
            out, self.closure_out = self.closure_out, []
            self.out += out
        # spec-param fns/methods never called: specialise
        # once with dummy closure / dummy trait struct so
        # body rejects are loud, not skipped
        for name, info in list(self.closure_fns.items()):
            if not any(k[0] == ("fn", name)
                       for k in self.spec_done):
                self.specialise_fn(
                    ("fn", name), name, info["index"],
                    info["sig"],
                    self._dummy_specs(name, info["sig"]))
        for (sname, mname), info in \
                list(self.methods.items()):
            sig = info.get("sig") or []
            if info.get("origin") != "inherent" or \
                    "index" not in info or not any(
                        k[0] in ("closure", "dyntrait",
                                 "boxdynfn") for k in sig):
                continue
            if not any(k[0] == ("method", sname, mname)
                       for k in self.spec_done):
                self.specialise_fn(
                    ("method", sname, mname),
                    f"{sname}_{mname}", info["index"], sig,
                    self._dummy_specs(
                        f"{sname}_{mname}", sig),
                    impl_struct=sname)
        while self.closure_out:
            out, self.closure_out = self.closure_out, []
            self.out += out
        # trait default bodies: checked once against a dummy
        # struct even when overridden / never implemented
        self.check_trait_defaults()
        while self.closure_out:
            out, self.closure_out = self.closure_out, []
            self.out += out
        # monomorphised generic instances, always emitted (even
        # if uncalled) so body rejects are loud, not skipped.
        for name, info in self.generic_fns.items():
            if name in self.mono_done:
                continue
            self.mono_done.add(name)
            saved = self.i
            self.i = info["index"]
            self.fn_item(name_override=info["mangled"],
                         type_params=set(info["params"]),
                         generic_params=info["params"])
            self.i = saved
        return "\n".join(self.decl_out + self.out) + "\n"

    def skip_attrs_pub(self):
        """#[allow(..)]/#[inline]/#[cold]/#[must_use] and pub /
        pub(crate) prefixes: visibility/lint surface, no semantics
        in this single-file subset. #[derive(Clone/Copy/PartialEq/
        Eq/PartialOrd/Ord)] on a struct is eaten (batch7: clone +
        lexicographic cmp generated by the transpiler; prescan
        registered the set) and recorded pending so a derive in
        front of anything else rejects loudly at that item.
        cfg/macro_use/unconfined/other derive traits stay loud."""
        while True:
            if self.peek()[0] == "#":
                line = self.next()[2]
                self.expect("[")
                name = self.expect("ID")
                if name[1] == "derive":
                    self.expect("(")
                    while True:
                        tr = self.expect("ID")
                        if tr[1] not in self.DERIVE_OK:
                            raise Rt2Sa3Error(
                                "AttributeUnsupported", line,
                                "#[derive(" + tr[1] + ")]")
                        self.pending_derives.append((tr[1], line))
                        if not self.accept(","):
                            break
                        if self.peek()[0] == ")":
                            break
                    self.expect(")")
                    self.expect("]")
                    continue
                if name[1] not in ("allow", "inline", "cold",
                                   "must_use", "deprecated"):
                    raise Rt2Sa3Error("AttributeUnsupported", line,
                                      "#[" + name[1] + "]")
                if self.peek()[0] == "(":
                    depth = 0
                    while True:
                        k = self.next()[0]
                        if k == "(": depth += 1
                        elif k == ")":
                            depth -= 1
                            if depth == 0: break
                        elif k == "EOF":
                            raise Rt2Sa3Error("AttributeUnsupported",
                                              line, "unterminated")
                self.expect("]")
                continue
            if self.at_kw("pub"):
                self.next()
                if self.peek()[0] == "(":
                    depth = 0
                    while True:
                        k = self.next()[0]
                        if k == "(": depth += 1
                        elif k == ")":
                            depth -= 1
                            if depth == 0: break
                continue
            return

    def struct_decl(self):
        self.pending_derives = []  # prescan already registered
        self.next()  # struct
        name = self.expect("ID")
        if name[1] in REJECT_KW or name[1] in (
                "fn", "let", "mut", "const", "if", "else", "while",
                "return", "break", "continue", "true", "false"):
            raise Rt2Sa3Error("BadStructName", name[2], name[1])
        if name[1] in self.declared or name[1] == "Result":
            raise Rt2Sa3Error("StructRedefinition", name[2], name[1])
        if self.peek()[0] == "<":
            raise Rt2Sa3Error("GenericUnsupported", self.peek()[2], name[1])
        if self.peek()[0] == "(":
            raise Rt2Sa3Error("StructTupleUnsupported", self.peek()[2],
                              name[1])
        if self.peek()[0] == ";":
            raise Rt2Sa3Error("StructUnitUnsupported", self.peek()[2],
                              name[1])
        self.expect("{")
        fields = []
        while self.peek()[0] != "}":
            self.skip_attrs_pub()
            if self.pending_derives:
                tr, line = self.pending_derives[0]
                raise Rt2Sa3Error(
                    "AttributeUnsupported", line,
                    "#[derive(" + tr + ")] only on a struct")
            f = self.expect("ID")
            if f[1] in [x for x, _ in fields]:
                raise Rt2Sa3Error("StructDuplicateField", f[2], f[1])
            self.expect(":")
            ft = self.next()
            if ft[0] == "&":
                if self.peek()[0] == "[":
                    raise Rt2Sa3Error(
                        "SliceFieldUnsupported", ft[2],
                        f"{name[1]}.{f[1]}: &[i64] field not "
                        "flattened in this prototype")
                if self.peek()[0] == "ID" and \
                        self.peek()[1] in ("str", "String"):
                    raise Rt2Sa3Error(
                        "StringFieldUnsupported", ft[2],
                        f"{name[1]}.{f[1]}: &str field")
                raise Rt2Sa3Error(
                    "BorrowFieldUnsupported", ft[2],
                    f"{name[1]}.{f[1]}: reference field")
            if ft[0] == "ID" and ft[1] in ("String", "str"):
                raise Rt2Sa3Error(
                    "StringFieldUnsupported", ft[2],
                    f"{name[1]}.{f[1]}: {ft[1]} field")
            if ft[0] == "ID" and ft[1] in CONT_PREFIX.values() \
                    and self.cont_builtin[ft[1]]:
                raise Rt2Sa3Error(
                    ft[1] + "FieldUnsupported", ft[2],
                    f"{name[1]}.{f[1]}: {ft[1]} field not "
                    "flattened in this prototype")
            if ft[0] != "ID":
                raise Rt2Sa3Error("StructFieldTypeUnsupported", ft[2],
                                  repr(ft[1]))
            if self.peek()[0] == "<":
                if ft[1] == "Vec" and self.vec_builtin:
                    raise Rt2Sa3Error(
                        "VecFieldUnsupported", ft[2],
                        f"{name[1]}.{f[1]}: Vec field not "
                        "flattened in this prototype")
                if ft[1] in CONT_PREFIX.values() and \
                        self.cont_builtin[ft[1]]:
                    raise Rt2Sa3Error(
                        ft[1] + "FieldUnsupported", ft[2],
                        f"{name[1]}.{f[1]}: {ft[1]} field not "
                        "flattened in this prototype")
                raise Rt2Sa3Error("GenericUnsupported", ft[2], ft[1])
            target = ft[1]
            while target in self.aliases:
                target = self.aliases[target]
            if target in self.payload_enums or \
                    target in self.builtins:
                raise Rt2Sa3Error(
                    "StructNestedFieldUnsupported", ft[2],
                    f"{name[1]}.{f[1]}: {ft[1]} payload field")
            if target in ("f32", "f64"):
                raise Rt2Sa3Error(
                    "FloatFieldUnsupported", ft[2],
                    f"{name[1]}.{f[1]}: float struct field not "
                    "modelled (sa3 struct field types are "
                    "i64-class)")
            if target in TYPES or target in self.enums:
                fields.append((f[1], "i64"))
            elif target in self.structs:
                # sa3 stores a nested struct as a ptr but field read
                # is not released (StructFieldTypeNotReleased), so a
                # nested field would be write-only: reject, not fake.
                raise Rt2Sa3Error("StructNestedFieldUnsupported", ft[2],
                                  f"{name[1]}.{f[1]}: {ft[1]}")
            else:
                raise Rt2Sa3Error("StructFieldTypeUnsupported", ft[2],
                                  ft[1])
            if not self.accept(","): break
        self.expect("}")
        if not fields:
            raise Rt2Sa3Error("StructEmptyUnsupported", name[2], name[1])
        self.structs[name[1]] = fields
        self.declared.add(name[1])
        inner = ", ".join(f"{f}: {ft}" for f, ft in fields)
        self.decl_out.append(f"struct {name[1]} {{ {inner} }}")

    def fn_item(self, name_override=None, type_params=None,
                generic_params=None, impl_struct=None,
                closure_subst=None, extra_params=None):
        """Parse one fn (free / generic instance / impl method)."""
        saved_cur = self.cur_impl_struct
        self.cur_impl_struct = impl_struct
        self.skip_attrs_pub()
        if self.pending_derives:
            tr, line = self.pending_derives[0]
            raise Rt2Sa3Error(
                "AttributeUnsupported", line,
                "#[derive(" + tr + ")] only on a struct")
        self.expect("ID")  # fn (caller checked; mono reparse too)
        name_tok = self.expect("ID")
        name = name_override or name_tok[1]
        if generic_params is not None:
            self.expect("<")
            for gp in generic_params:
                self.expect("ID")
                if not self.accept(","): break
            self.expect(">")
        elif self.peek()[0] == "<":
            if self.const_generic_ahead():
                raise Rt2Sa3Error("ConstGenericUnsupported",
                                  self.peek()[2], name + "<const ...>")
            raise Rt2Sa3Error("GenericUnsupported", self.peek()[2], name)
        saved_tp = self.type_params
        if type_params is not None:
            self.type_params = type_params
        saved_impl = self.current_impl
        self.current_impl = impl_struct
        self.expect("(")
        params, param_names = [], []
        param_env = {}
        self.scopes.append({})
        self.binding_kinds.append({})
        self_kind, self_fields, prologue = None, {}, []
        fn_self_ptr = None
        if self.peek()[0] != ")":
            while True:
                bt = self.peek()
                # self forms (impl only)
                if impl_struct is not None and (
                        bt[0] == "&" or
                        (bt[0] == "ID" and bt[1] in ("self", "mut"))):
                    save = self.i
                    is_ref = bool(self.accept("&"))
                    is_mut = bool(self.accept("ID", "mut"))
                    if self.at_kw("self"):
                        self.next()
                        if self.peek()[0] == ":":
                            raise Rt2Sa3Error(
                                "SelfUnsupported", bt[2],
                                "typed self")
                        self_kind = "refmut" if is_ref and \
                            is_mut else "ref" if is_ref else \
                            "value"
                        if self_kind == "refmut":
                            fn_self_ptr = self._unique_name(
                                "__rt_selfp_ptr")
                            params.append(
                                f"{fn_self_ptr}: ptr")
                            for i, (field, _) in enumerate(
                                    self.structs[impl_struct]):
                                local = f"__rt_self_{field}"
                                self_fields[field] = local
                                prologue.append(
                                    f" let mut {local} = load "
                                    f"{fn_self_ptr}+{i * 8} "
                                    "as i64")
                            self.register_borrow(
                                ("self",), True,
                                "__rt_self_borrow")
                        else:
                            for field, _ in \
                                    self.structs[impl_struct]:
                                pname = f"__rt_selfp_{field}"
                                params.append(f"{pname}: i64")
                                local = f"__rt_self_{field}"
                                self_fields[field] = local
                                prologue.append(
                                    f" let mut {local} = "
                                    f"{pname} + 0")
                        if not self.accept(","): break
                        if self.peek()[0] == ")": break
                        continue
                    self.i = save
                if bt[0] in ("&", "&&"):
                    if self.peek(1)[1] == "self" or \
                            (self.peek(1)[1] == "mut" and
                             self.peek(2)[1] == "self"):
                        raise Rt2Sa3Error(
                            "SelfUnsupported", bt[2],
                            "self receiver outside impl")
                    raise Rt2Sa3Error(
                        "BorrowPatternUnsupported", bt[2],
                        "reference parameter pattern")
                if bt[0] == "ID" and bt[1] == "ref":
                    raise Rt2Sa3Error("RefUnsupported", bt[2], "ref")
                pmut = False
                if self.at_kw("mut"):
                    pmut = True
                    self.next()
                    bt = self.peek()
                    if bt[0] in ("&", "&&"):
                        raise Rt2Sa3Error(
                            "BorrowPatternUnsupported", bt[2],
                            "reference parameter pattern")
                    if bt[0] == "ID" and bt[1] == "ref":
                        raise Rt2Sa3Error("RefUnsupported", bt[2], "ref")
                p = self.expect("ID")
                if p[1] == "self":
                    raise Rt2Sa3Error("SelfUnsupported", p[2])
                self.expect(":")
                tyv = self.ty()
                kind, pty = tyv[0], tyv[1]
                param_names.append(p[1])
                if kind == "struct":
                    # by-value: field slots in, struct rebuilt in
                    # the callee; caller mutations are not seen and
                    # callee field writes do not write back (Rust
                    # value semantics for this scalar-field subset)
                    emitted = self.declare_struct(
                        p[1], p[2], pty, pmut)
                    param_env[p[1]] = pty
                    param_env[emitted] = pty
                    vals = []
                    for f, _ in self.structs[pty]:
                        pname = f"__rt_sp_{p[1]}_{f}"
                        params.append(f"{pname}: i64")
                        vals.append(f"{f}: {pname}")
                    kw = "let mut" if pmut else "let"
                    prologue.append(
                        f" {kw} {emitted} = {pty} "
                        f"{{ {', '.join(vals)} }}")
                elif kind == "payload":
                    base = self.declare_payload(p[1], p[2], pty, pmut)
                    param_env[p[1]] = None
                    kw = "let mut" if pmut else "let"
                    for i in range(self.payload_slots(pty)):
                        pname = f"__rt_pp_{p[1]}_{i}"
                        params.append(f"{pname}: i64")
                        prologue.append(
                            f" {kw} {base}_{i} = {pname} + 0")
                elif kind == "string":
                    base = self.declare_string(p[1], p[2], pty,
                                               pmut)
                    param_env[p[1]] = None
                    kw = "let mut" if pmut else "let"
                    for i in range(STR_SLOTS):
                        pname = f"__rt_strp_{p[1]}_{i}"
                        params.append(f"{pname}: i64")
                        prologue.append(
                            f" {kw} {base}_{i} = {pname} + 0")
                elif kind in ("vec", "slice"):
                    # by value: len+elem slots in, rebuilt in the
                    # callee; callee push/write never writes back.
                    # A slice param is the same slots marked
                    # read-only (snapshot at the borrow point).
                    base = self.declare_vec(p[1], p[2], pmut) \
                        if kind == "vec" else \
                        self.declare_slice(p[1], p[2], pmut)
                    param_env[p[1]] = None
                    kw = "let mut" if pmut else "let"
                    for i in range(VEC_SLOTS):
                        pname = f"__rt_vp_{p[1]}_{i}"
                        params.append(f"{pname}: i64")
                        prologue.append(
                            f" {kw} {base}_{i} = {pname} + 0")
                elif kind in NESTED_KINDS:
                    # by value: flat nested slots in, rebuilt
                    # in the callee; callee writes never write
                    # back (snapshot copy semantics)
                    base = self.declare_nested(
                        p[1], p[2], kind, pmut)
                    param_env[p[1]] = None
                    kw = "let mut" if pmut else "let"
                    for i in range(NESTED_SLOTS[kind]):
                        pname = f"__rt_np_{p[1]}_{i}"
                        params.append(f"{pname}: i64")
                        prologue.append(
                            f" {kw} {base}_{i} = {pname} + 0")
                elif kind in CONT_PREFIX:
                    # by value: flat slots in, rebuilt in the
                    # callee; callee insert/remove never writes
                    # back to the caller
                    base = self.declare_cont(p[1], p[2], kind,
                                             pmut)
                    param_env[p[1]] = None
                    kw = "let mut" if pmut else "let"
                    for i in range(STD_SLOTS[kind]):
                        pname = f"__rt_cp2_{p[1]}_{i}"
                        params.append(f"{pname}: i64")
                        prologue.append(
                            f" {kw} {base}_{i} = {pname} + 0")
                elif kind in ("closure", "boxdynfn"):
                    param_env[p[1]] = None
                    subst = (closure_subst or {}).get(p[1])
                    if subst is None or subst[0] != "closure":
                        raise Rt2Sa3Error(
                            "ClosureParamUnsupported", p[2],
                            f"{p[1]}: closure param only via "
                            "specialised call")
                    if subst[1].get("ret") != tyv[2]:
                        raise Rt2Sa3Error(
                            "ClosureTypeMismatch", p[2],
                            f"{p[1]}: closure return "
                            f"{self.agg_kind_name(subst[1].get('ret'))} vs "
                            f"{self.agg_kind_name(tyv[2])}")
                    marker = self.fresh().replace("__rt_t",
                                                  "__rt_clv")
                    self.scopes[-1][p[1]] = marker
                    self.closure_defs[marker] = subst[1]
                elif kind == "dyntrait":
                    # &dyn Trait / impl Trait param, specialised
                    # per concrete struct: field slots arrive as
                    # trailing extra params, struct rebuilt here
                    # and marked dyn so only trait methods call
                    subst = (closure_subst or {}).get(p[1])
                    if subst is None or subst[0] != "dyntrait":
                        raise Rt2Sa3Error(
                            "DynParamUnsupported", p[2],
                            f"{p[1]}: dyn/impl Trait param "
                            "only via specialised call")
                    _tag, trait, sname, fparams = subst
                    if tyv[2] == "refmut":
                        raise Rt2Sa3Error(
                            "DynMutUnsupported", p[2],
                            f"{p[1]}: &mut dyn {trait} "
                            "(field writes would not "
                            "write back)")
                    if trait != tyv[1]:
                        raise Rt2Sa3Error(
                            "DynTraitMismatch", p[2],
                            f"{p[1]}: {trait} vs {tyv[1]}")
                    emitted = self.declare_struct(
                        p[1], p[2], sname, pmut)
                    param_env[p[1]] = sname
                    param_env[emitted] = sname
                    self.dyn_bases[emitted] = trait
                    self.dyn_forms[emitted] = tyv[2]
                    vals = [f"{f}: {fp}" for (f, _), fp in
                            zip(self.structs[sname], fparams)]
                    kw = "let mut" if pmut else "let"
                    prologue.append(
                        f" {kw} {emitted} = {sname} "
                        f"{{ {', '.join(vals)} }}")
                elif kind in ("dynfn", "dynbare"):
                    raise Rt2Sa3Error(
                        "DynUnsupported", p[2],
                        f"{p[1]}: bare dyn type is unsized")
                elif kind == "vecdynfn":
                    raise Rt2Sa3Error(
                        "DynVecParamUnsupported", p[2],
                        f"{p[1]}: Vec<dyn Fn(..)> parameter "
                        "not modelled (local binding only)")
                elif kind in ("tuple", "array"):
                    raise Rt2Sa3Error(
                        kind.capitalize() + "ParamUnsupported", p[2],
                        f"{p[1]}: {kind} {pty}")
                elif kind in REF_KINDS:
                    param_env[p[1]] = None
                    self.bind_ref_param(p[1], p[2], pmut, kind,
                                        pty, params, prologue)
                elif kind == "float":
                    param_env[p[1]] = None
                    emitted = self.declare_float(p[1], p[2],
                                                 pmut, pty)
                    params.append(f"{emitted}: {pty}")
                else:
                    param_env[p[1]] = None
                    _em = self.declare(p[1], p[2], pmut)
                    if kind == "ioerror":
                        self.io_errors.add(_em)
                    params.append(f"{_em}: {pty}")
                if not self.accept(","): break
                if self.peek()[0] == ")": break
        self.expect(")")
        if self.at_kw("where"):
            raise Rt2Sa3Error("WhereUnsupported", self.peek()[2], name)
        ret, ret_kind = "i64", None
        void_ret = True
        never_ret = False
        float_ret = None
        if self.accept("->"):
            if self.peek()[0] == "!":
                # batch7: never return -> ! ; body must diverge
                # (panic!/todo! trap), falloff traps below
                self.next()
                never_ret = True
                void_ret = False
                ret = "i64"
            elif self.peek()[0] == "(" and self.peek(1)[0] == ")":
                self.next(); self.next()
                ret = "i64"
            else:
                void_ret = False
                tyv = self.ty()
                kind, ret = tyv[0], tyv[1]
                if kind == "float":
                    float_ret = ret
                if kind in self.AGG_KINDS:
                    # struct/payload (incl. custom enum and
                    # Option/Result)/tuple/array/string:
                    # fam-ret flattening, slot0 (len for
                    # string) in the return word
                    ret_kind, ret = (kind, ret), "i64"
                elif kind == "closure":
                    raise Rt2Sa3Error("ClosureReturnUnsupported",
                                      self.peek()[2])
                elif kind == "dyntrait":
                    raise Rt2Sa3Error(
                        "ImplTraitReturnUnsupported"
                        if tyv[2] == "impl" else
                        "DynReturnUnsupported",
                        self.peek()[2],
                        f"return {'impl' if tyv[2] == 'impl' else '&dyn'} "
                        f"{tyv[1]} escape not modelled")
                elif kind in ("boxdynfn", "dynfn", "dynbare"):
                    raise Rt2Sa3Error(
                        "DynReturnUnsupported",
                        self.peek()[2],
                        "Box<dyn Fn(..)> / dyn Fn return "
                        "escape not modelled")
                elif kind == "vecdynfn":
                    raise Rt2Sa3Error(
                        "DynVecReturnUnsupported",
                        self.peek()[2],
                        "Vec<dyn Fn(..)> return not modelled")
                elif kind in REF_KINDS:
                    raise Rt2Sa3Error(
                        "BorrowReturnUnsupported",
                        self.peek()[2],
                        "reference return is frozen; only "
                        "&str flat copy returns")
                if kind == "slice":
                    raise Rt2Sa3Error(
                        "SliceReturnUnsupported",
                        self.peek()[2],
                        "&[i64] return not modelled (snapshot "
                        "slice has no lifetime to return)")
                if kind == "vec" and (
                        impl_struct is not None or
                        generic_params is not None or
                        closure_subst is not None or
                        name_tok[1] == "main"):
                    # Vec return is a plain-free-fn surface in
                    # this prototype (impl/generic/closure/main
                    # stay loud); the ABI itself is fam-ret's
                    raise Rt2Sa3Error(
                        "VecReturnUnsupported",
                        self.peek()[2],
                        "Vec return only from a plain free fn")
                if kind in CONT_PREFIX and (
                        impl_struct is not None or
                        generic_params is not None or
                        closure_subst is not None or
                        name_tok[1] == "main"):
                    raise Rt2Sa3Error(
                        CONT_PREFIX[kind] + "ReturnUnsupported",
                        self.peek()[2],
                        f"{CONT_PREFIX[kind]} return only from "
                        "a plain free fn")
                if kind in NESTED_KINDS and (
                        impl_struct is not None or
                        generic_params is not None or
                        closure_subst is not None or
                        name_tok[1] == "main"):
                    raise Rt2Sa3Error(
                        "NestedReturnUnsupported",
                        self.peek()[2],
                        "nested-container return only from a "
                        "plain free fn")
        if self.at_kw("where"):
            raise Rt2Sa3Error("WhereUnsupported", self.peek()[2], name)
        if name == "main":
            if float_ret is not None:
                raise Rt2Sa3Error(
                    "FloatMainReturnUnsupported", name_tok[2],
                    "main cannot return " + float_ret)
            if ret_kind is not None:
                raise Rt2Sa3Error(
                    "PayloadReturnUnsupported"
                    if ret_kind[0] == "payload" and
                    ret_kind[1] in self.builtins
                    else "StringMainReturnUnsupported"
                    if ret_kind[0] == "string"
                    else "MainReturnUnsupported", name_tok[2],
                    f"main cannot return "
                    f"{self.agg_kind_name(ret_kind)}")
            ret = "i32"
        if extra_params:
            params += [f"{ep}: i64" for ep in extra_params]
        out_name = None
        if ret_kind is not None and \
                self.agg_slot_count(ret_kind) > 1:
            out_name = self.out_param_name()
            params.append(f"{out_name}: ptr")
        self.env_stack = [param_env]
        self.temp_ty = {}
        self.temp_given = {}
        self.ctx = []
        self.loops = []
        self.expired_for = set()
        saved_self = self.self_info
        saved_self_ptr = self.self_ptr
        self.self_info = (impl_struct, self_kind, self_fields) \
            if impl_struct is not None else None
        self.self_ptr = fn_self_ptr \
            if impl_struct is not None else None
        self.ret_ctx_stack.append(
            {"kind": ret_kind, "out": out_name, "name": name,
             "float": float_ret})
        saved_ret, saved_out = self.cur_ret, self.cur_out
        self.cur_ret = ret_kind[1] if ret_kind is not None and \
            ret_kind[0] == "payload" and \
            ret_kind[1] in self.builtins else None
        self.cur_out = out_name
        try:
            body = self.block(1, "fn", tail_ok=True)
        finally:
            self.ret_ctx_stack.pop()
            self.self_info = saved_self
            self.self_ptr = saved_self_ptr
            self.type_params = saved_tp
            self.current_impl = saved_impl
            self.cur_ret, self.cur_out = saved_ret, saved_out
        self.scopes.pop()
        self.binding_kinds.pop()
        if void_ret:
            trap = self.fresh()
            body = body + [f"L_RT_VOID_{trap[6:]}:",
                           " return 0"]
        if never_ret:
            trap = self.fresh()
            body = body + [f"L_RT_NEVER_{trap[6:]}:",
                           f" let {trap} = 1 / 0",
                           " return 0"]
        if not void_ret and not never_ret and ret_kind is None:
            trap = self.fresh()
            body = body + [f"L_RT_FALLOFF_{trap[6:]}:",
                           f" let {trap} = 1 / 0",
                           " return 0"]
        if ret_kind == ("vec", "i64") or \
                (ret_kind is not None and
                 ret_kind[0] in tuple(CONT_PREFIX) + NESTED_KINDS):
            # falloff trap: reaching the end of a Vec/container
            # fn without returning one panics; the label keeps
            # it legal SA after a terminating return/if-else
            trap = self.fresh()
            body = body + [f"L_RT_VEC_FALLOFF_{trap[6:]}:",
                           f" let {trap} = 1 / 0",
                           " return 0"]
        self.out.append(f"@{name}({', '.join(params)}) -> {ret}:")
        self.out += prologue + body
        self.out.append("")
        self.cur_impl_struct = saved_cur

    def _dyn_dummy_struct(self, trait):
        """Synthetic struct implementing `trait` with stub
        methods, for checking an uncalled dyn/impl-param fn
        body (same caliber as trait-default dummy checks:
        dead code, trait-sig ABI). Registered in trait_impls
        so forwarding a dyn param inside the body resolves."""
        if trait not in self.traits:
            raise Rt2Sa3Error("TraitUnknown", 0, "dyn " + trait)
        if trait in self.dyn_dummy:
            return self.dyn_dummy[trait]
        dummy = f"__rt_dyncheck_{trait}"
        k = 1
        while dummy in self.all_ids or dummy in self.structs:
            k += 1; dummy = f"__rt_dyncheck_{trait}_{k}"
        self.dyn_dummy[trait] = dummy
        self.structs[dummy] = [("__rt_dummy_f", "i64")]
        self.decl_out.append(
            f"struct {dummy} {{ __rt_dummy_f: i64 }}")
        impl = {"methods": {}, "line": 0}
        self.trait_impls[(trait, dummy)] = impl
        tinfo = self.traits[trait]
        for mname in tinfo["order"]:
            sig = tinfo["methods"][mname]["sig"]
            kinds = [self._classify_type(t, dummy)
                     for _n, t, _l in sig["params"]]
            mangled = self._trait_mangled(trait, dummy, mname)
            rk = self._ret_kind_of_vals(sig["ret"], dummy)
            info = {"mangled": mangled, "arity": len(kinds),
                    "self_kind": sig["self_kind"], "sig": kinds,
                    "ret": rk,
                    "ret_payload": rk[1]
                    if rk is not None and rk[0] == "payload"
                    and rk[1] in self.builtins else None,
                    "line": sig["line"], "origin": trait,
                    "default": False}
            impl["methods"][mname] = info
            self.methods[(dummy, mname)] = info
            slots = 1 if sig["self_kind"] == "refmut" else \
                len(self.structs[dummy]) \
                if sig["self_kind"] else 0
            for kind in kinds:
                if kind[0] in self.AGG_KINDS:
                    slots += self.agg_slot_count(kind)
                elif kind[0] == "refstruct":
                    slots += len(self.structs[kind[1]])
                elif kind[0] in ("closure", "dyntrait",
                                 "boxdynfn"):
                    raise Rt2Sa3Error(
                        "DynParamUnsupported", sig["line"],
                        f"{trait}::{mname}: dyn/closure param "
                        "of a trait method")
                else:
                    slots += 1
            ps = [f"__rt_tp{i}: i64" for i in range(slots)]
            body = []
            if rk is not None and \
                    self.agg_slot_count(rk) > 1:
                ps.append("__rt_out: ptr")
                body += [
                    f" store __rt_out+{i * 8}, 0 as i64"
                    for i in range(
                        self.agg_slot_count(rk) - 1)]
            self.out.append(
                f"@{mangled}({', '.join(ps)}) -> i64:")
            self.out += body
            self.out.append(" return 0")
            self.out.append("")
        return dummy

    def _dummy_specs(self, base, sig):
        """Dummy spec entries for checking an uncalled
        specialised fn/method body once."""
        specs = {}
        for idx, kind in enumerate(sig):
            if kind[0] in ("closure", "boxdynfn"):
                dummy = {"mangled":
                         f"__rt_cl_dummy_{base}_{idx}",
                         "sig": [("scalar",)] * kind[1],
                         "ret": kind[2] if len(kind) > 2
                         else None,
                         "captures": [], "depth": 0}
                ps = [f"__rt_d{i}: i64"
                      for i in range(kind[1])]
                body = []
                if dummy["ret"] is not None and \
                        self.agg_slot_count(dummy["ret"]) > 1:
                    ps.append("__rt_out: ptr")
                    body += [
                        f" store __rt_out+{i * 8}, 0 as i64"
                        for i in range(
                            self.agg_slot_count(
                                dummy["ret"]) - 1)]
                self.out.append(
                    f"@{dummy['mangled']}({', '.join(ps)}) "
                    "-> i64:")
                self.out += body
                self.out.append(" return 0")
                self.out.append("")
                specs[idx] = ("closure", dummy, [])
            elif kind[0] == "dyntrait":
                if kind[2] == "refmut":
                    raise Rt2Sa3Error(
                        "DynMutUnsupported", 0,
                        f"&mut dyn {kind[1]} (field writes "
                        "would not write back)")
                dummy = self._dyn_dummy_struct(kind[1])
                specs[idx] = ("dyntrait", (kind[1], dummy),
                              ["0"] *
                              len(self.structs[dummy]))
        return specs

    def specialise_fn(self, owner, base, index, sig, specs,
                      impl_struct=None):
        """Emit (once per concrete combination) a copy of a
        closure/dyn/impl-param fn or method with each spec
        param substituted: closure captures and dyn concrete
        struct fields become trailing extra params in sig
        order. specs: {sig index: ("closure", info, slots) |
        ("dyntrait", (trait, struct), slots)}. Returns
        (mangled, extra param names). No vtable: dispatch is
        static per concrete type (batch8 fam-dyn)."""
        concrete = tuple(
            (idx, spec[0],
             spec[1]["mangled"] if spec[0] == "closure"
             else spec[1][1])
            for idx, spec in sorted(specs.items()))
        key = (owner, concrete)
        if key in self.spec_done:
            return self.spec_done[key]
        suffix = "_".join(str(c[2]) for c in concrete)
        mangled = f"__rt_cspec_{base}_{suffix}"
        k = 1
        while mangled in self.all_ids:
            k += 1
            mangled = f"__rt_cspec_{base}_{suffix}_{k}"
        extra_params, subst_by_idx = [], {}
        for idx in sorted(specs):
            spec = specs[idx]
            if spec[0] == "closure":
                info = spec[1]
                subst_info = dict(info)
                new_caps = []
                for cap in info["captures"]:
                    label = cap[0]
                    nslots = cap[3] if len(cap) > 3 else 1
                    ckind = cap[4] if len(cap) > 4 else None
                    cp = f"__rt_scap_{label}"
                    j = 1
                    while cp in self.all_ids or \
                            cp in extra_params:
                        j += 1
                        cp = f"__rt_scap_{label}_{j}"
                    if nslots == 1:
                        extra_params.append(cp)
                    else:
                        extra_params += [f"{cp}_{i}"
                                         for i in
                                         range(nslots)]
                    new_caps.append(
                        (label, cp, cp, nslots, ckind))
                subst_info["captures"] = new_caps
                subst_info["depth"] = 0
                subst_by_idx[idx] = ("closure", subst_info)
            else:
                trait, sname = spec[1]
                fparams = []
                for f, _ in self.structs[sname]:
                    fp = f"__rt_dynp_{idx}_{f}"
                    j = 1
                    while fp in self.all_ids or \
                            fp in extra_params:
                        j += 1
                        fp = f"__rt_dynp_{idx}_{f}_{j}"
                    fparams.append(fp)
                    extra_params.append(fp)
                subst_by_idx[idx] = ("dyntrait", trait, sname,
                                     fparams)
        # param names from the header tokens (sig excludes a
        # self receiver, header parts include it)
        toks = self.toks
        open_idx = index + 2
        parts, depth, start, j = [], 0, open_idx + 1, open_idx
        while j < len(toks):
            kk = toks[j][0]
            if kk in ("(", "[", "<"):
                depth += 1
            elif kk in (")", "]", ">"):
                depth -= 1
                if depth == 0:
                    if start < j: parts.append((start, j))
                    break
            elif kk == ">>":
                depth -= 2
            elif kk == "<<":
                depth += 2
            elif kk == "," and depth == 1:
                parts.append((start, j)); start = j + 1
            j += 1
        if parts and impl_struct is not None:
            a, b = parts[0]
            seg = toks[a:b]
            if any(x[1] == "self" for x in seg) and \
                    not any(x[0] == ":" for x in seg):
                parts = parts[1:]
        subst = {}
        for idx, (a, b) in enumerate(parts):
            if idx in subst_by_idx:
                pname = next(x[1] for x in toks[a:b]
                             if x[0] == "ID" and x[1] != "mut")
                subst[pname] = subst_by_idx[idx]
        saved = (self.i, self.scopes, self.binding_kinds,
                 self.env_stack, self.ctx, self.loops,
                 self.expired_for, self.arm_tail, self.self_info,
                 self.temp_ty, self.temp_given, self.match_scrut,
                 self.closure_stack)
        self.i = index
        self.scopes, self.binding_kinds = [], []
        self.ctx, self.loops = [], []
        self.arm_tail, self.self_info = None, None
        self.match_scrut = None
        self.closure_stack = []
        # register before parsing: a recursive call with the
        # same concrete types resolves to this specialisation
        self.spec_done[key] = (mangled, extra_params)
        try:
            self.fn_item(name_override=mangled,
                         closure_subst=subst,
                         extra_params=extra_params,
                         impl_struct=impl_struct)
        finally:
            (self.i, self.scopes, self.binding_kinds,
             self.env_stack, self.ctx, self.loops,
             self.expired_for, self.arm_tail, self.self_info,
             self.temp_ty, self.temp_given, self.match_scrut,
             self.closure_stack) = saved
        return mangled, extra_params

    def _skip_fn_body(self):
        """Skip a fn item at the cursor (spec-param fn/method:
        specialised at call sites, dummy-checked at end)."""
        depth = 0
        while True:
            k = self.next()[0]
            if k == "{":
                depth += 1
            elif k == "}":
                depth -= 1
                if depth == 0: break
            elif k == "EOF":
                raise Rt2Sa3Error("UnterminatedBlock",
                                  self.peek()[2])

    def item(self):
        self.skip_attrs_pub()
        t = self.peek()
        if self.pending_derives and not self.at_kw("struct"):
            tr, line = self.pending_derives[0]
            raise Rt2Sa3Error(
                "AttributeUnsupported", line,
                "#[derive(" + tr + ")] only on a struct")
        if t[0] == "ID" and t[1] in REJECT_KW and \
                t[1] not in ("impl", "type", "use", "pub", "trait"):
            if t[1] in ("struct", "enum") and \
                    self.header_has_generic():
                raise Rt2Sa3Error(t[1].capitalize() + "GenericUnsupported",
                                  t[2], t[1] + " <...>")
            raise Rt2Sa3Error(REJECT_KW[t[1]], t[2], t[1])
        if t[0] == "ID" and t[1] in ("struct", "enum") and \
                self.header_has_generic():
            raise Rt2Sa3Error(t[1].capitalize() + "GenericUnsupported",
                              t[2], t[1] + " <...>")
        if self.at_kw("enum"):
            _, _, self.i = self.parse_enum_at(self.i)
            return
        if self.at_kw("struct"):
            self.struct_decl()
            return
        if self.at_kw("trait"):
            # prescan_traits already validated the declaration and
            # registered required/default methods; default bodies
            # are generated per impl (and dummy-checked at end)
            self.next()
            name = self.expect("ID")
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("TraitGenericUnsupported",
                                  self.peek()[2], name[1] + "<...>")
            if self.peek()[0] == ":":
                raise Rt2Sa3Error("TraitBoundUnsupported",
                                  self.peek()[2],
                                  name[1] + ": supertrait bound")
            if self.at_kw("where"):
                raise Rt2Sa3Error("WhereUnsupported",
                                  self.peek()[2], name[1])
            self.expect("{")
            self.i = self._span_end(self.i - 1)
            return
        if self.at_kw("type"):
            self.next()
            name = self.expect("ID")
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("TypeAliasGenericUnsupported",
                                  self.peek()[2], name[1])
            self.expect("=")
            if self.peek()[0] != "ID" or self.peek(1)[0] != ";":
                raise Rt2Sa3Error("TypeAliasUnsupported",
                                  self.peek()[2], name[1])
            target = self.next()
            self.expect(";")
            resolved = target[1]
            while resolved in self.aliases:
                resolved = self.aliases[resolved]
            if resolved not in TYPES and resolved not in self.enums \
                    and resolved not in self.structs and \
                    resolved not in ("String", "f32", "f64"):
                raise Rt2Sa3Error("TypeAliasUnsupported", target[2],
                                  target[1])
            self.aliases[name[1]] = target[1]
            return
        if self.at_kw("use"):
            self.next()
            segs = [self.expect("ID")[1]]
            grouped = None
            while self.accept("::"):
                if self.peek()[0] == "*":
                    raise Rt2Sa3Error("UseUnsupported", self.peek()[2],
                                      "glob use")
                if self.peek()[0] == "{":
                    # grouped use of builtins / defined names:
                    # use std::collections::{HashMap, HashSet};
                    self.next()
                    grouped = []
                    while self.peek()[0] != "}":
                        grouped.append(self.expect("ID")[1])
                        if self.at_kw("as"):
                            raise Rt2Sa3Error(
                                "UseUnsupported", self.peek()[2],
                                "grouped rename use")
                        if not self.accept(","):
                            break
                        if self.peek()[0] == "}":
                            break
                    self.expect("}")
                    break
                segs.append(self.expect("ID")[1])
            alias = None
            if grouped is None and self.accept("ID", "as"):
                alias = self.expect("ID")[1]
            self.expect(";")
            if segs[:2] == ["std", "fs"] or segs[:1] == ["fs"]:
                raise Rt2Sa3Error(
                    "FsUnsupported", t[2],
                    "::".join(segs) + ": no real file IO in "
                    "SA run (verified libc externs unknown, "
                    "fd_* constant stubs)")
            if grouped is not None:
                for last in grouped:
                    if segs[-1] == "mem" and last in (
                            "replace", "swap", "take",
                            "size_of", "align_of"):
                        self.mem_imports.add(last)
                        continue
                    if last == "Ordering" and \
                            self.ordering_builtin:
                        continue
                    if segs in (["std", "io"], ["io"]) and \
                            last in ("Result", "Error",
                                     "ErrorKind"):
                        self.io_imports.add(last)
                        continue
                    if last in ("mem", "cmp", "time", "path",
                                "collections"):
                        continue
                    if last == "Vec" and self.vec_builtin:
                        continue
                    if last in CONT_PREFIX.values() and \
                            self.cont_builtin[last]:
                        continue
                    if last in self.structs or \
                            last in self.enums or \
                            last in self.aliases or \
                            last in TYPES or last == "String" or \
                            last in self.fns or \
                            last in self.generic_fns or \
                            last in self.traits:
                        continue
                    raise Rt2Sa3Error(
                        "UseUnsupported", t[2],
                        "::".join(segs) + "::{" + last +
                        "} (not defined in this file)")
                return
            last = segs[-1]
            if segs[-2:-1] == ["mem"] and last in (
                    "replace", "swap", "take", "size_of",
                    "align_of"):
                if alias:
                    raise Rt2Sa3Error("UseUnsupported", t[2],
                                      "mem fn rename use")
                self.mem_imports.add(last)
                return
            if last == "Ordering" and self.ordering_builtin \
                    and not alias:
                return
            if segs in (["std", "io", "Result"],
                        ["std", "io", "Error"],
                        ["std", "io", "ErrorKind"],
                        ["io", "Result"], ["io", "Error"],
                        ["io", "ErrorKind"]) and not alias:
                self.io_imports.add(last)
                return
            if last in ("mem", "cmp", "time", "path",
                        "collections") and not alias:
                return
            if last == "Vec" and self.vec_builtin and not alias:
                return
            if last in CONT_PREFIX.values() and \
                    self.cont_builtin[last] and not alias:
                return
            if last in self.structs or last in self.enums or \
                    last in self.aliases or last in TYPES or \
                    last == "String":
                if alias:
                    self.aliases[alias] = last
                return
            if last in self.fns or last in self.generic_fns:
                if alias:
                    raise Rt2Sa3Error("UseUnsupported", t[2],
                                      "fn rename use")
                return
            if last in self.traits:
                if alias:
                    raise Rt2Sa3Error("UseUnsupported", t[2],
                                      "trait rename use")
                return
            raise Rt2Sa3Error("UseUnsupported", t[2],
                              "::".join(segs) +
                              " (not defined in this file)")
        if self.at_kw("impl"):
            self.next()
            if self.peek()[0] == "<":
                raise Rt2Sa3Error("ImplGenericUnsupported",
                                  self.peek()[2], "impl<...>")
            if self.peek()[0] == "!":
                raise Rt2Sa3Error("TraitImplUnsupported",
                                  self.peek()[2], "negative impl")
            first = self.expect("ID")
            if self.at_kw("for"):
                # impl Trait for Struct (validated in prescan;
                # defaults generated below for unoverridden ones)
                trait = first[1]
                self.next()  # for
                sname_tok = self.expect("ID")
                sname = self._resolve_alias(sname_tok[1])
                if trait not in self.traits:
                    raise Rt2Sa3Error("TraitUnknown", first[2], trait)
                if sname not in self.structs:
                    raise Rt2Sa3Error(
                        "TraitImplUnsupported", sname_tok[2],
                        f"impl {trait} for {sname_tok[1]}: not a "
                        "known struct")
                impl = self.trait_impls.get((trait, sname), {})
                provided = set()
                self.expect("{")
                while self.peek()[0] != "}":
                    self.skip_attrs_pub()
                    if self.at_kw("type"):
                        raise Rt2Sa3Error(
                            "TraitAssocTypeUnsupported",
                            self.peek()[2], trait + "::type")
                    if self.at_kw("const"):
                        raise Rt2Sa3Error(
                            "TraitAssocConstUnsupported",
                            self.peek()[2], trait + "::const")
                    if not self.at_kw("fn"):
                        raise Rt2Sa3Error("ImplUnsupported",
                                          self.peek()[2],
                                          repr(self.peek()[1]))
                    mname = self.peek(1)[1]
                    info = impl.get("methods", {}).get(mname)
                    self.fn_item(
                        name_override=info["mangled"] if info
                        else None,
                        impl_struct=sname)
                    provided.add(mname)
                self.expect("}")
                # generate defaults this impl did not override
                tinfo = self.traits[trait]
                for mname in tinfo["order"]:
                    tmethod = tinfo["methods"][mname]
                    if tmethod["required"] or mname in provided:
                        continue
                    info = impl["methods"][mname]
                    saved = self.i
                    self.i = tmethod["index"]
                    self.fn_item(name_override=info["mangled"],
                                 impl_struct=sname)
                    self.i = saved
                return
            sname = first
            if sname[1] not in self.structs:
                raise Rt2Sa3Error("ImplUnsupported", sname[2],
                                  sname[1] + " is not a known struct")
            self.expect("{")
            while self.peek()[0] != "}":
                self.skip_attrs_pub()
                if not self.at_kw("fn"):
                    raise Rt2Sa3Error("ImplUnsupported",
                                      self.peek()[2],
                                      repr(self.peek()[1]))
                # mangled name from prescan registry; a trait
                # method of the same name must not shadow the
                # inherent body being emitted here
                mname = self.peek(1)[1]
                info = self.methods.get((sname[1], mname))
                if info is not None and \
                        info.get("origin") != "inherent":
                    info = None
                if info is not None and any(
                        k[0] in ("closure", "dyntrait",
                                 "boxdynfn")
                        for k in info.get("sig") or []):
                    # dyn/closure-param method: specialised
                    # per concrete type at call sites (batch8)
                    self._skip_fn_body()
                    continue
                self.fn_item(
                    name_override=info["mangled"] if info else None,
                    impl_struct=sname[1])
            self.expect("}")
            return
        if self.at_kw("const"):
            # top-level const: same lowering as stmt const, hoisted
            # into decl_out (before fns; after struct decls).
            save_out = self.out
            lines = self.stmt(0)
            self.decl_out += lines
            return
        if self.at_kw("fn"):
            if self.peek(1)[0] == "ID" and \
                    self.peek(1)[1] in self.closure_fns and \
                    self.peek(2)[0] == "(":
                # closure-param fn: specialised per closure at
                # call sites; an uncalled one is still checked by
                # specialising with a dummy closure at program end
                depth = 0
                while True:
                    k = self.next()[0]
                    if k == "{":
                        depth += 1
                    elif k == "}":
                        depth -= 1
                        if depth == 0: break
                    elif k == "EOF":
                        raise Rt2Sa3Error("UnterminatedBlock",
                                          self.peek()[2])
                return
            if self.peek(1)[0] == "ID" and self.peek(2)[0] == "<":
                # generic fn: skip here, mono instance at end
                depth = 0
                while True:
                    k = self.next()[0]
                    if k == "{": depth += 1
                    elif k == "}":
                        depth -= 1
                        if depth == 0: break
                    elif k == "EOF":
                        raise Rt2Sa3Error("UnterminatedBlock",
                                          self.peek()[2])
                return
            self.fn_item()
            return
        raise Rt2Sa3Error("ItemUnsupported", t[2], repr(t[1]))

def transpile(src):
    return Parser(desugar_let_patterns(expand_macros(lex(src)))).program()

if __name__ == "__main__":
    src = open(sys.argv[1]).read() if len(sys.argv) > 1 else sys.stdin.read()
    try:
        sys.stdout.write(transpile(src))
    except Rt2Sa3Error as e:
        print(f"rt2sa3: {e}", file=sys.stderr)
        sys.exit(2)
