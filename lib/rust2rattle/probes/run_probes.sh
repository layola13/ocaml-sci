#!/bin/sh
# rust2rattle probe runner: convert each probe .rs, compile the
# .rt with rattle --unproved against the prebuilt std .rti set,
# run, and diff against the .expected output.
# probe04_unsupported is a negative probe: conversion must fail
# loudly with file:line.
#
# Environment:
#   RUST2RATTLE          converter binary
#                        (default: <repo>/_build/default/lib/rust2rattle/rust2rattle.exe)
#   RATTLE               rattle compiler binary (required)
#   RATTLE_STD_PREBUILT  dir with the 7 prebuilt std crates
#                        (.rti/.rtc/.rtg/.rts sets, required)
#   PROBE_WORK           scratch dir (default: mktemp -d)
#   CC                   C compiler for the png link image
#                        (default cc; needs zlib, -lz)
#
# Probes declaring `pub mod png;` use the link pipeline
# instead of `rattle build`: the png shim's DEFLATE body
# is an unsafe extern "C" call into system zlib
# (shims/png_zlib_shim.c), and foreign code requires
# imports -> cc image -> link --image.  Missing cc/zlib
# fails the probe loudly; there is no stored fallback.
set -u

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
repo=$(CDPATH= cd -- "$here/../../.." && pwd)
RUST2RATTLE=${RUST2RATTLE:-$repo/_build/default/lib/rust2rattle/rust2rattle.exe}
RATTLE=${RATTLE:?set RATTLE to the rattle compiler binary}
P=${RATTLE_STD_PREBUILT:?set RATTLE_STD_PREBUILT to the prebuilt std dir}
work=${PROBE_WORK:-$(mktemp -d)}
mkdir -p "$work"
echo "work dir: $work"

pass=0
fail=0

build_and_run() {
    name=$1
    "$RATTLE" build --crate-name "$name" --output "$work/$name.bin" \
        --unproved \
        --library-crates core,os,global,access,alloc,heap,std \
        core="$P/core.rti" \
        os="$P/os.rti,core" \
        global="$P/global.rti,core" \
        access="$P/access.rti,core,os" \
        alloc="$P/alloc.rti,core,global" \
        heap="$P/heap.rti,core,access,os" \
        std="$P/std.rti,core,access,alloc,global,heap,os" \
        "$name=$work/$name.rt,core,std" \
        >"$work/$name.build.log" 2>&1
}

# Link pipeline for foreign-code (png/zlib) probes:
# five-piece crate, imports object naming the foreign
# symbols, system cc links image with the C shim + -lz,
# rattle link --image embeds it (final binary then
# dynamically needs libz.so.1 at runtime).
build_and_run_link() {
    name=$1
    ifaces="--interface $P/core.rti --interface $P/os.rti --interface $P/global.rti --interface $P/access.rti --interface $P/alloc.rti --interface $P/heap.rti --interface $P/std.rti"
    cifaces="--codegen-interface $P/core.rtc --codegen-interface $P/os.rtc --codegen-interface $P/global.rtc --codegen-interface $P/access.rtc --codegen-interface $P/alloc.rtc --codegen-interface $P/heap.rtc --codegen-interface $P/std.rtc"
    # shellcheck disable=SC2086
    "$RATTLE" interface --crate-name "$name" \
        --library-crates core,os,global,access,alloc,heap,std \
        $ifaces $cifaces \
        --output "$work/$name.rti" "$work/$name.rt" \
        >"$work/$name.build.log" 2>&1 || return 1
    # shellcheck disable=SC2086
    "$RATTLE" codegen-interface --crate-name "$name" \
        --library-crates core,os,global,access,alloc,heap,std \
        $ifaces $cifaces \
        --output "$work/$name.rtc" "$work/$name.rt" \
        >>"$work/$name.build.log" 2>&1 || return 1
    # shellcheck disable=SC2086
    "$RATTLE" bodies --crate-name "$name" \
        --library-crates core,os,global,access,alloc,heap,std \
        $ifaces $cifaces \
        --output "$work/$name.rtb" "$work/$name.rt" \
        >>"$work/$name.build.log" 2>&1 || return 1
    "$RATTLE" export --crate-name "$name" \
        --output "$work/$name.rtg" "$work/$name.rtb" \
        >>"$work/$name.build.log" 2>&1 || return 1
    "$RATTLE" object --crate-name "$name" \
        --output "$work/$name.rts" "$work/$name.rtb" \
        "$P/core.rtg" "$P/os.rtg" "$P/global.rtg" "$P/access.rtg" \
        "$P/alloc.rtg" "$P/heap.rtg" "$P/std.rtg" \
        >>"$work/$name.build.log" 2>&1 || return 1
    "$RATTLE" imports --crate-name "$name" \
        --output "$work/$name.imports.o" "$work/$name.rts" \
        "$P/core.rts" "$P/os.rts" "$P/global.rts" "$P/access.rts" \
        "$P/alloc.rts" "$P/heap.rts" "$P/std.rts" \
        >>"$work/$name.build.log" 2>&1 || return 1
    "${CC:-cc}" -O2 -o "$work/$name.image" \
        "$work/$name.imports.o" \
        "$here/../shims/png_zlib_shim.c" -lpthread -lz \
        >>"$work/$name.build.log" 2>&1 || return 1
    "$RATTLE" link --crate-name "$name" \
        --output "$work/$name.bin" --unproved \
        --image "$work/$name.image" "$work/$name.rts" \
        "$P/core.rts" "$P/os.rts" "$P/global.rts" "$P/access.rts" \
        "$P/alloc.rts" "$P/heap.rts" "$P/std.rts" \
        >>"$work/$name.build.log" 2>&1
}

for rs in "$here"/probe*.rs; do
    name=$(basename "$rs" .rs)
    echo "== $name"
    if [ "$name" = "probe04_unsupported" ]; then
        if "$RUST2RATTLE" "$rs" -o "$work/$name.rt" \
            >"$work/$name.convert.log" 2>&1; then
            echo "FAIL $name: conversion succeeded, expected loud error"
            fail=$((fail + 1))
        elif grep -q "probe04_unsupported.rs:3:" "$work/$name.convert.log"; then
            echo "PASS $name (loud error with file:line)"
            cat "$work/$name.convert.log"
            pass=$((pass + 1))
        else
            echo "FAIL $name: error without file:line"
            cat "$work/$name.convert.log"
            fail=$((fail + 1))
        fi
        continue
    fi
    if ! "$RUST2RATTLE" "$rs" -o "$work/$name.rt" \
        >"$work/$name.convert.log" 2>&1; then
        echo "FAIL $name: conversion failed"
        cat "$work/$name.convert.log"
        fail=$((fail + 1))
        continue
    fi
    cat "$work/$name.convert.log"
    # glam shim module sits beside the converted crate root
    cp "$here/../shims/glam.rt" "$work/glam.rt"
    cp "$here/../shims/rayon.rt" "$work/rayon.rt"
    cp "$here/../shims/png.rt" "$work/png.rt"
    cp "$here/../shims/crc32fast.rt" "$work/crc32fast.rt"
    if ! build_and_run "$name"; then
        echo "FAIL $name: rattle build failed"
        cat "$work/$name.build.log"
        fail=$((fail + 1))
        continue
    fi
    "$work/$name.bin" >"$work/$name.out" 2>"$work/$name.err"
    rc=$?
    if [ $rc -ne 0 ]; then
        echo "FAIL $name: run exit $rc"
        cat "$work/$name.out" "$work/$name.err"
        fail=$((fail + 1))
    elif diff -u "$here/$name.expected" "$work/$name.out" \
        >"$work/$name.diff"; then
        echo "PASS $name"
        pass=$((pass + 1))
    else
        echo "FAIL $name: output differs"
        cat "$work/$name.diff"
        fail=$((fail + 1))
    fi
done

# Direct .rt probes (shim layer): compile as-is, no conversion.
# Used for shim surface the converter parser cannot yet accept
# from .rs input (e.g. Vec4::select); see probe07 header.
for rt in "$here"/probe*.rt; do
    [ -e "$rt" ] || continue
    name=$(basename "$rt" .rt)
    echo "== $name (direct .rt)"
    cp "$rt" "$work/$name.rt"
    cp "$here/../shims/glam.rt" "$work/glam.rt"
    cp "$here/../shims/rayon.rt" "$work/rayon.rt"
    cp "$here/../shims/png.rt" "$work/png.rt"
    cp "$here/../shims/crc32fast.rt" "$work/crc32fast.rt"
    if grep -q '^pub mod png;' "$work/$name.rt"; then
        build_fn=build_and_run_link
    else
        build_fn=build_and_run
    fi
    if ! "$build_fn" "$name"; then
        echo "FAIL $name: rattle build failed"
        cat "$work/$name.build.log"
        fail=$((fail + 1))
        continue
    fi
    "$work/$name.bin" >"$work/$name.out" 2>"$work/$name.err"
    rc=$?
    if [ $rc -ne 0 ]; then
        echo "FAIL $name: run exit $rc"
        cat "$work/$name.out" "$work/$name.err"
        fail=$((fail + 1))
    elif diff -u "$here/$name.expected" "$work/$name.out" \
        >"$work/$name.diff"; then
        echo "PASS $name"
        pass=$((pass + 1))
    else
        echo "FAIL $name: output differs"
        cat "$work/$name.diff"
        fail=$((fail + 1))
    fi
done

echo "probes: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
