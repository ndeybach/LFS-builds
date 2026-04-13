#!/usr/bin/env bash

set -euo pipefail

# Copy the staged app prefix into a runtime-oriented prefix and prune files that
# are useful for development or packaging, but not needed for the packaged app.
#
# Input:  build/stage/prefix/
# Output: build/stage/runtime-prefix/

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/common.sh"

lock_dir="$build_dir/.runtime-prefix.lock"

acquire_lock() {
    while ! mkdir "$lock_dir" 2>/dev/null; do
        sleep 1
    done
}

release_lock() {
    rmdir "$lock_dir" 2>/dev/null || true
}

prune_path() {
    local target="$1"

    if [[ -e "$target" || -L "$target" ]]; then
        rm -rf "$target"
    fi
}

prune_glob() {
    local pattern="$1"
    local match=""

    shopt -s nullglob globstar
    for match in $pattern; do
        rm -rf "$match"
    done
    shopt -u nullglob globstar
}

require_stage_dir_path "$default_stage_dir"

acquire_lock
trap release_lock EXIT

if [[ -f "$clean_stage_dir/.cleanup-stamp" && "$clean_stage_dir/.cleanup-stamp" -nt "$default_stage_dir" && "$clean_stage_dir/.cleanup-stamp" -nt "${BASH_SOURCE[0]}" ]]; then
    printf 'cleaned runtime prefix already up to date at %s\n' "$clean_stage_dir" >&2
    exit 0
fi

rm -rf "$clean_stage_dir"
mkdir -p "$clean_stage_dir"
cp -a "$default_stage_dir/." "$clean_stage_dir/"

# Safe directory-level cleanup.
#
# Keep `targets/`: CUDA runtime packages install the real shared objects there
# and expose top-level `lib/*.so` symlinks that point into that tree.
prune_path "$clean_stage_dir/include"
prune_path "$clean_stage_dir/cmake"
prune_path "$clean_stage_dir/man"
prune_path "$clean_stage_dir/share/aclocal"
prune_path "$clean_stage_dir/share/applications"
prune_path "$clean_stage_dir/share/bash-completion"
prune_path "$clean_stage_dir/share/doc"
prune_path "$clean_stage_dir/share/gtk-doc"
prune_path "$clean_stage_dir/share/info"
prune_path "$clean_stage_dir/share/man"
prune_path "$clean_stage_dir/share/metainfo"
prune_path "$clean_stage_dir/share/pkgconfig"
prune_path "$clean_stage_dir/share/zsh"
prune_path "$clean_stage_dir/lib/cmake"
prune_path "$clean_stage_dir/lib/pkgconfig"
prune_glob "$clean_stage_dir/lib/python3.*/test"
prune_glob "$clean_stage_dir/lib/python3.*/turtledemo"
prune_glob "$clean_stage_dir/lib/python3.*/idlelib"

# Runtime bundles do not need these developer/test trees from vendored deps.
prune_glob "$clean_stage_dir/lib/python3.*/site-packages/**/tests"
prune_glob "$clean_stage_dir/lib/python3.*/site-packages/**/test"
prune_glob "$clean_stage_dir/lib/python3.*/site-packages/**/*.egg-info"
prune_glob "$clean_stage_dir/share/**/examples"
prune_glob "$clean_stage_dir/share/**/tests"
prune_glob "$clean_stage_dir/share/**/test"

# Remove static and libtool archives that are never used at runtime.
prune_glob "$clean_stage_dir/lib/**/*.a"
prune_glob "$clean_stage_dir/lib/**/*.la"

# Trim obvious developer/helper binaries while keeping the app launcher and the
# Python/uv tools that may still be useful at runtime.
prune_glob "$clean_stage_dir/bin/android*"
prune_glob "$clean_stage_dir/bin/assistant6"
prune_glob "$clean_stage_dir/bin/designer6"
prune_glob "$clean_stage_dir/bin/kmap2qmap6"
prune_glob "$clean_stage_dir/bin/lcheck6"
prune_glob "$clean_stage_dir/bin/lconvert6"
prune_glob "$clean_stage_dir/bin/linguist6"
prune_glob "$clean_stage_dir/bin/lrelease6"
prune_glob "$clean_stage_dir/bin/lrelease-pro6"
prune_glob "$clean_stage_dir/bin/ltext2id6"
prune_glob "$clean_stage_dir/bin/lupdate6"
prune_glob "$clean_stage_dir/bin/lupdate-pro6"
prune_glob "$clean_stage_dir/bin/pixeltool6"
prune_glob "$clean_stage_dir/bin/qdbus6"
prune_glob "$clean_stage_dir/bin/qdbusviewer6"
prune_glob "$clean_stage_dir/bin/qdistancefieldgenerator6"
prune_glob "$clean_stage_dir/bin/qdoc6"
prune_glob "$clean_stage_dir/bin/qmake6"
prune_glob "$clean_stage_dir/bin/qml6"
prune_glob "$clean_stage_dir/bin/qmleasing6"
prune_glob "$clean_stage_dir/bin/qmlls6"
prune_glob "$clean_stage_dir/bin/qmlpreview6"
prune_glob "$clean_stage_dir/bin/qmlscene6"
prune_glob "$clean_stage_dir/bin/qtdiag6"
prune_glob "$clean_stage_dir/bin/qtplugininfo6"
prune_glob "$clean_stage_dir/bin/wasmdeployqt6"
prune_glob "$clean_stage_dir/bin/x86_64-conda-linux-gnu-ld"

touch "$clean_stage_dir/.cleanup-stamp"

printf 'prepared cleaned runtime prefix at %s\n' "$clean_stage_dir" >&2
