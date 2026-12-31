#!/bin/sh
# symplect3d whole-program assembly (rust2rattle batch 9C+):
# convert the corpus, build shim crates + lib crate as
# .rti/.rtc/.rtb/.rtg/.rts five-piece sets, then build the
# bin crate with rattle --unproved against the prebuilt std.
# No rustc, no proofs.  See docs/rust2rattle-assembly.md.
#
# The png shim links its DEFLATE body from system zlib
# (shims/png_zlib_shim.c, single C point), so the bin
# stage is the foreign-code pipeline: bin crate
# five-piece set, rattle imports, system cc links the
# image (imports.o + png_zlib_shim.c -lz), rattle link
# --image.  `rattle build` cannot take --image.  The
# final binary dynamically needs libz.so.1 at runtime.
# Missing cc/zlib fails loudly (set -e); no fallback.
#
# Environment:
#   RUST2RATTLE          converter binary
#                        (default: <repo>/_build/default/lib/rust2rattle/rust2rattle.exe)
#   RATTLE               rattle compiler binary (required)
#   RATTLE_STD_PREBUILT  dir with the 7 prebuilt std crates (required)
#   SYMPLECT3D_SRC       corpus src/ dir (required)
#   ASM_OUT              output dir (default: mktemp -d)
#   STAGE                convert|shims|lib|bin|all (default all;
#                        later stages reuse earlier outputs in ASM_OUT)
#   CC                   C compiler for the link image
#                        (default cc; needs zlib, -lz)
set -eu

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
repo=$(CDPATH= cd -- "$here/../.." && pwd)
RUST2RATTLE=${RUST2RATTLE:-$repo/_build/default/lib/rust2rattle/rust2rattle.exe}
RATTLE=${RATTLE:?set RATTLE to the rattle compiler binary}
P=${RATTLE_STD_PREBUILT:?set RATTLE_STD_PREBUILT to the prebuilt std dir}
SRC=${SYMPLECT3D_SRC:?set SYMPLECT3D_SRC to the symplect3d src dir}
OUT=${ASM_OUT:-$(mktemp -d)}
STAGE=${STAGE:-all}
mkdir -p "$OUT/lib" "$OUT/bin" "$OUT/crates"
echo "assembly out: $OUT (stage $STAGE)"

STD_IFACES="--interface $P/core.rti --interface $P/os.rti --interface $P/global.rti --interface $P/access.rti --interface $P/alloc.rti --interface $P/heap.rti --interface $P/std.rti"
STD_CIFACES="--codegen-interface $P/core.rtc --codegen-interface $P/os.rtc --codegen-interface $P/global.rtc --codegen-interface $P/access.rtc --codegen-interface $P/alloc.rtc --codegen-interface $P/heap.rtc --codegen-interface $P/std.rtc"
STD_EXPORTS="$P/core.rtg $P/os.rtg $P/global.rtg $P/access.rtg $P/alloc.rtg $P/heap.rtg $P/std.rtg"
LIBCRATES=core,os,global,access,alloc,heap,std

# build_crate NAME ROOT_RT EXTRA_IFACES EXTRA_CIFACES EXTRA_EXPORTS
build_crate() {
    name=$1; root=$2; xif=$3; xcif=$4; xexp=$5
    echo "== crate $name: interface"
    # shellcheck disable=SC2086
    "$RATTLE" interface --crate-name "$name" \
        --library-crates "$LIBCRATES" \
        $STD_IFACES $xif $STD_CIFACES $xcif \
        --output "$OUT/crates/$name.rti" "$root"
    echo "== crate $name: codegen-interface"
    # shellcheck disable=SC2086
    "$RATTLE" codegen-interface --crate-name "$name" \
        --library-crates "$LIBCRATES" \
        $STD_IFACES $xif $STD_CIFACES $xcif \
        --output "$OUT/crates/$name.rtc" "$root"
    echo "== crate $name: bodies"
    # shellcheck disable=SC2086
    "$RATTLE" bodies --crate-name "$name" \
        --library-crates "$LIBCRATES" \
        $STD_IFACES $xif $STD_CIFACES $xcif \
        --output "$OUT/crates/$name.rtb" "$root"
    echo "== crate $name: export"
    "$RATTLE" export --crate-name "$name" \
        --output "$OUT/crates/$name.rtg" "$OUT/crates/$name.rtb"
    echo "== crate $name: object"
    # shellcheck disable=SC2086
    "$RATTLE" object --crate-name "$name" \
        --output "$OUT/crates/$name.rts" \
        "$OUT/crates/$name.rtb" $STD_EXPORTS $xexp
}

if [ "$STAGE" = convert ] || [ "$STAGE" = all ]; then
    # lib tree: everything except bin-only files and the
    # excluded-feature trees (gpu wgpu, soft_tissue
    # adult-motion).  device/output are in both trees
    # (Rust double-compile shape).
    (cd "$SRC" && find . -name '*.rs' | sort) | while read -r rel; do
        rel=${rel#./}
        case "$rel" in
            main.rs|machine.rs|proof.rs|proof/*|gpu.rs|gpu/*|soft_tissue.rs|soft_tissue/*)
                continue ;;
        esac
        mkdir -p "$OUT/lib/$(dirname "$rel")"
        # rattle resolves [mod scenes;] to scenes.rt, not
        # scenes/mod.rt
        case "$rel" in
            */mod.rs) out="$OUT/lib/${rel%/mod.rs}.rt" ;;
            *) out="$OUT/lib/${rel%.rs}.rt" ;;
        esac
        echo "convert lib $rel"
        "$RUST2RATTLE" "$SRC/$rel" -o "$out" --quiet
    done
    # bin tree: main + its private mods; symplect3d:: stays
    # the extern lib crate name.
    for rel in main.rs device.rs machine.rs output.rs proof.rs \
               proof/json.rs proof/sha256.rs; do
        mkdir -p "$OUT/bin/$(dirname "$rel")"
        out="$OUT/bin/${rel%.rs}.rt"
        echo "convert bin $rel"
        "$RUST2RATTLE" "$SRC/$rel" -o "$out" --quiet --keep-self-crate
    done
fi

if [ "$STAGE" = shims ] || [ "$STAGE" = all ]; then
    for shim in glam rayon png crc32fast; do
        cp "$here/shims/$shim.rt" "$OUT/crates/$shim.rt"
        build_crate "$shim" "$OUT/crates/$shim.rt" "" "" ""
    done
fi

SHIM_IFACES="--interface $OUT/crates/glam.rti --interface $OUT/crates/rayon.rti --interface $OUT/crates/png.rti --interface $OUT/crates/crc32fast.rti"
SHIM_CIFACES="--codegen-interface $OUT/crates/glam.rtc --codegen-interface $OUT/crates/rayon.rtc --codegen-interface $OUT/crates/png.rtc --codegen-interface $OUT/crates/crc32fast.rtc"
SHIM_EXPORTS="$OUT/crates/glam.rtg $OUT/crates/rayon.rtg $OUT/crates/png.rtg $OUT/crates/crc32fast.rtg"

if [ "$STAGE" = lib ] || [ "$STAGE" = all ]; then
    build_crate symplect3d "$OUT/lib/lib.rt" \
        "$SHIM_IFACES" "$SHIM_CIFACES" "$SHIM_EXPORTS"
fi

if [ "$STAGE" = bin ] || [ "$STAGE" = all ]; then
    echo "== bin crate (link pipeline: png/zlib foreign code)"
    build_crate symplect3d_bin "$OUT/bin/main.rt" \
        "$SHIM_IFACES --interface $OUT/crates/symplect3d.rti" \
        "$SHIM_CIFACES --codegen-interface $OUT/crates/symplect3d.rtc" \
        "$SHIM_EXPORTS $OUT/crates/symplect3d.rtg"
    ALL_RTS="$OUT/crates/symplect3d_bin.rts $OUT/crates/symplect3d.rts $OUT/crates/glam.rts $OUT/crates/rayon.rts $OUT/crates/png.rts $OUT/crates/crc32fast.rts $P/core.rts $P/os.rts $P/global.rts $P/access.rts $P/alloc.rts $P/heap.rts $P/std.rts"
    echo "== imports"
    # shellcheck disable=SC2086
    "$RATTLE" imports --crate-name symplect3d_bin \
        --output "$OUT/imports.o" $ALL_RTS
    echo "== image (cc + png_zlib_shim.c -lz)"
    "${CC:-cc}" -O2 -o "$OUT/image" \
        "$OUT/imports.o" "$here/shims/png_zlib_shim.c" \
        -lpthread -lz
    echo "== link --image"
    # shellcheck disable=SC2086
    "$RATTLE" link --crate-name symplect3d_bin \
        --output "$OUT/symplect3d.bin" --unproved \
        --image "$OUT/image" $ALL_RTS
    echo "built $OUT/symplect3d.bin"
fi
