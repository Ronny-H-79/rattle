#!/usr/bin/env bash
# Copyright 2026 Open Rattle contributors
# SPDX-License-Identifier: Apache-2.0
#
# The one command that proves the Rattle function, builds the Rust program
# and joins the two into a program that runs:
#
#     ./run.sh
#
# It needs a published Rattle (Linux, x86-64): $RATTLE_HOME, or
# ~/.rattle/current, or the folder `rattle` on PATH points into. See
# ../../docs/RUST.md.
set -euo pipefail

# A relative RATTLE_HOME names a folder from where the user stands, so make
# it absolute before changing into this folder.
if [ -n "${RATTLE_HOME:-}" ]; then
    case $RATTLE_HOME in
        /*) ;;
        *) RATTLE_HOME=$PWD/$RATTLE_HOME ;;
    esac
    export RATTLE_HOME
fi

here=$(cd "$(dirname "$0")" && pwd)
cd "$here"

valid_rattle() {
    [ -n "$1" ] && [ -x "$1/cargo-rattle" ] && [ -x "$1/rattle" ] && [ -f "$1/std/core.rto" ]
}

# The folder a PATH entry lives in, with symlinks resolved (a package in
# ~/.rattle/current/installed/bin or a Homebrew link must still count).
path_dir() {
    local resolved
    resolved=$(readlink -f "$1" 2>/dev/null || printf '%s' "$1")
    dirname "$resolved"
}

rattle_home=${RATTLE_HOME:-}
if [ -z "$rattle_home" ]; then
    for cand in "$HOME/.rattle/current"; do
        if valid_rattle "$cand"; then rattle_home=$cand; break; fi
    done
fi
if [ -z "$rattle_home" ] && command -v rattle >/dev/null 2>&1; then
    cand=$(path_dir "$(command -v rattle)")
    if valid_rattle "$cand"; then rattle_home=$cand; fi
fi
if [ -z "$rattle_home" ] && command -v cargo-rattle >/dev/null 2>&1; then
    cand=$(path_dir "$(command -v cargo-rattle)")
    if valid_rattle "$cand"; then rattle_home=$cand; fi
fi
if [ -z "$rattle_home" ]; then
    for cand in "$HOME/.rattle/rattle-x86_64-linux" "$HOME/.rattle"; do
        if valid_rattle "$cand"; then rattle_home=$cand; break; fi
    done
fi

valid_rattle "$rattle_home" || {
    echo "run.sh: no published Rattle found (looked in \$RATTLE_HOME, ~/.rattle/current, the PATH and ~/.rattle)" >&2
    echo "unpack a release (see ../../docs/RUST.md) and set RATTLE_HOME to its folder" >&2
    exit 2
}

build="$here/build"
mkdir -p "$build"

# A theorem from an earlier run must not satisfy the guard below.
rm -f "$build/prove/prove/crates/span/span.theorem"

echo "== proving the Rattle function (rattle/src/lib.rt)"
# --compiler pins the package chosen above: without it cargo-rattle picks
# its own compiler ($RATTLE_COMPILER, a toolchain, or `rattle` on PATH),
# and proof kit, objects and std/ could come from different releases.
"$rattle_home/cargo-rattle" prove --lib --compiler "$rattle_home" \
    --manifest-path "$here/rattle/Rattle.json" --target-dir "$build/prove"
# Do not build or join anything on a failed or skipped proof: the theorem
# file is the proof step's evidence, and `set -e` alone would not stop a
# prove that somehow left none behind.
[ -f "$build/prove/prove/crates/span/span.theorem" ] || {
    echo "run.sh: prove left no theorem for span; refusing to continue" >&2
    exit 1
}

echo "== building the Rattle library (no proofs in this step)"
"$rattle_home/cargo-rattle" build --lib --compiler "$rattle_home" \
    --manifest-path "$here/rattle/Rattle.json" --target-dir "$build/rattle"
object="$build/rattle/debug/span.rto"

echo "== naming the exports for the Rust linker (build/imports.o)"
"$rattle_home/rattle" imports --crate-name span --output "$build/imports.o" "$object"

echo "== building the Rust program against those names (build/image)"
# Pin the target and its folder: CARGO_TARGET_DIR or build.target-dir /
# build.target in a user's cargo config must not move the binary (or leave
# a stale one from an earlier run at the place cp would read). The flags go
# through CARGO_ENCODED_RUSTFLAGS (unit-separator joined), not RUSTFLAGS:
# RUSTFLAGS is split at spaces, so a checkout path with a space would break
# the link-arg.
# Cargo compares the flag text, not imports.o's contents, so a changed
# library (a new export in lib.rt) with unchanged Rust sources would be
# treated as up to date, and merely deleting the old binary does not help
# either (cargo restores it from deps/ without relinking). Touching the
# crate's one source file forces a recompile and a relink against the
# imports.o just written above.
touch "$here/src/main.rs"
CARGO_ENCODED_RUSTFLAGS=$(printf -- '-C\x1flink-arg=%s' "$build/imports.o") \
    cargo build --release --offline \
    --target x86_64-unknown-linux-gnu --target-dir "$here/target"
cp "$here/target/x86_64-unknown-linux-gnu/release/rust-example" "$build/image"

echo "== joining the Rattle library into the Rust image (build/app)"
# The joined program is unproved as a whole: the link step below is the
# only way to join a library that foreign code (here: Rust's `main`) calls,
# and no verdict covers a program like that. What `prove` above checked is
# the Rattle function's own contract, for every argument that meets it.
"$rattle_home/rattle" link --unproved --crate-name span \
    --output "$build/app" --image "$build/image" "$object" \
    "$rattle_home/std/core.rto" "$rattle_home/std/os.rto" \
    "$rattle_home/std/access.rto" "$rattle_home/std/heap.rto" \
    "$rattle_home/std/global.rto" "$rattle_home/std/alloc.rto" \
    "$rattle_home/std/std.rto"

echo "== running the joined program"
"$build/app"
