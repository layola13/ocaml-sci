#!/bin/sh
# rattle-sla full-crate assembly check (batch 2, 2027-01-01).
# Usage: ./assemble.sh [real|diag] [interface|bodies]
#   real (default): check src/main.rt as-is.  Currently fails with
#     exactly 2 errors: crate::compiler_version and crate::duck_db
#     do not exist yet (lib/compiler_version.ml, lib/duck_db.ml are
#     outside the 19 lib/sla modules; sla_def_cache.rt references
#     them).  That abort hides every body error behind it.
#   diag: copy src/ to a temp dir, append signature-only placeholder
#     modules (compiler_version / duck_db / interp, bodies panic
#     loudly -- never fake success) to the COPY's main.rt, and check
#     that.  This is a diagnostic caliber only: interface PASS /
#     bodies N under diag is NOT a real-tree pass.  The placeholders
#     live only here so the real tree stays honest until the real
#     modules are transcribed (BEAR question: SA-side dependency
#     crates vs transcribe into this crate).
# Rattle + precompiled std .rti/.rtc, --unproved family caliber:
# interface/bodies steps only, no proofs, no rustc, no build/link.
set -u
MODE=${1:-real}
STEP=${2:-interface}
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
RATTLE=${RATTLE:-$HOME/workspace/goals/goal/hidden_files/slabob-exp/rattle-oracle/rattle}
STD=${STD:-$HOME/workspace/goals/goal/hidden_files/rattle-prebuilt-std-20261231/stdlib-prebuilt}
case "$MODE" in real|diag) ;; *) echo "usage: $0 [real|diag] [interface|bodies]" >&2; exit 2;; esac
case "$STEP" in interface|bodies) ;; *) echo "usage: $0 [real|diag] [interface|bodies]" >&2; exit 2;; esac

ROOT="$DIR/src/main.rt"
TMP=""
if [ "$MODE" = diag ]; then
    TMP=$(mktemp -d /tmp/rattle-sla-assemble.XXXXXX) || exit 2
    trap 'rm -rf "$TMP"' EXIT INT TERM
    cp -a "$DIR/src" "$TMP/src" || exit 2
    cat >> "$TMP/src/main.rt" <<'PLACEHOLDER'

// ===== DIAG-ONLY placeholders (assemble.sh diag; not in real tree) =====
// Signatures derived from the call sites in sla_def_cache.rt /
// sla_frontend.rt.  Bodies panic loudly; replacing these with the
// real compiler_version / duck_db / interp transcriptions is owed
// work, and diag numbers must never be quoted as real-tree results.
pub mod compiler_version {
    pub fn version() -> String {
        panic!("TODO-RS diag placeholder: compiler_version::version not transcribed")
    }
    pub fn cache_epoch() -> i64 {
        panic!("TODO-RS diag placeholder: compiler_version::cache_epoch not transcribed")
    }
    pub fn cache_tag_of(_version: &String, _epoch: i64) -> String {
        panic!("TODO-RS diag placeholder: compiler_version::cache_tag_of not transcribed")
    }
    pub fn cache_tag() -> String {
        panic!("TODO-RS diag placeholder: compiler_version::cache_tag not transcribed")
    }
}

pub mod duck_db {
    #[derive(Clone, Debug, PartialEq, Eq, Hash, Drop)]
    pub struct Db {
        pub placeholder: i64,
    }
    #[derive(Clone, Debug, PartialEq, Eq, Hash, Drop)]
    pub enum Value {
        Text(String),
    }
    // def_cache writes duck_db::Text(s) (OCaml constructor path).
    pub use Value::Text;
    fn die<T>() -> Result<T, String> {
        Err("TODO-RS diag placeholder: duck_db not transcribed".to_string())
    }
    pub fn load(_path: String) -> Result<Db, String> { die() }
    pub fn open_db(_unit: ()) -> Db {
        panic!("TODO-RS diag placeholder: duck_db::open_db not transcribed")
    }
    pub fn table_names(_db: Db) -> Vec<String> {
        panic!("TODO-RS diag placeholder: duck_db::table_names not transcribed")
    }
    pub fn create_table(_db: Db, _name: String, _cols: Vec<String>) -> Result<(), String> { die() }
    pub fn create_index(_db: Db, _name: String, _col: String) -> Result<(), String> { die() }
    pub fn select_all(_db: Db, _table: String) -> Result<Vec<Vec<Value>>, String> { die() }
    pub fn lookup_many_by(
        _db: Db,
        _table: String,
        _col: String,
        _keys: Vec<Value>,
    ) -> Result<Vec<Vec<Vec<Value>>>, String> { die() }
    pub fn delete_where<F: FnMut(Vec<Value>) -> bool + Drop>(
        _db: Db,
        _table: String,
        _pred: F,
    ) -> Result<(), String> { die() }
    pub fn upsert_changed_rows(
        _db: Db,
        _table: String,
        _key_col: String,
        _rows: Vec<Vec<Value>>,
    ) -> Result<(), String> { die() }
    pub fn insert(_db: Db, _table: String, _row: Vec<Value>) -> Result<(), String> { die() }
    pub fn save(_db: Db, _path: String) -> Result<(), String> { die() }
}

pub mod interp {
    pub fn run_module<A: FnMut(&str) + Drop, B: FnMut(&str) + Drop>(
        _m: &crate::syntax::Module,
        _args: &[String],
        _limit: Option<i64>,
        _stdout: &mut A,
        _stderr: &mut B,
    ) -> i64 {
        panic!("TODO-RS diag placeholder: interp::run_module not in crate")
    }
}
PLACEHOLDER
    ROOT="$TMP/src/main.rt"
fi

OUT=$(mktemp /tmp/rattle-sla-assemble-out.XXXXXX) || exit 2
trap 'rm -rf "$TMP"; rm -f "$OUT"' EXIT INT TERM
# 7 precompiled std crates, every transitive dep as interface pair.
set -- "$STEP" --crate-name rattle_sla --output "$OUT" \
    --library-crates core,os,global,access,alloc,heap,std
for c in core os global access alloc heap std; do
    set -- "$@" --interface "$STD/$c.rti" --codegen-interface "$STD/$c.rtc"
done
echo "assemble: mode=$MODE step=$STEP root=$ROOT"
"$RATTLE" "$@" "$ROOT"
rc=$?
echo "assemble: mode=$MODE step=$STEP exit=$rc"
exit $rc
