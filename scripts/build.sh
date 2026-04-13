#!/usr/bin/env bash

set -euo pipefail

# Build the recipe into this repo's local filesystem channel.
#
# Modes:
#   standard  regular rattler-build invocation
#   cache     enables ccache and --no-build-id for stable cache keys
#
# Output root: build/rattler_build_outputs/
# Extra rattler-build flags may be appended after the mode.

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/common.sh"
load_bundle_metadata

record_built_app_package() {
    local render_json=""
    local package_file=""

    render_json="$(mktemp)"

    rattler-build build --render-only --recipe recipe -m recipe/variants.yaml "$@" >"$render_json"

    package_file="$(python - <<'PY' "$render_json" "$bundle_conda_package_name"
import json
import sys

with open(sys.argv[1], "r", encoding="utf-8") as fh:
    rendered = json.load(fh)

target_name = sys.argv[2]

for output in rendered:
    package = output["recipe"]["package"]
    if package["name"] != target_name:
        continue

    archive_type = output["build_configuration"]["packaging_settings"]["archive_type"]
    if archive_type == "conda":
        extension = ".conda"
    elif archive_type == "tar-bz2":
        extension = ".tar.bz2"
    else:
        raise SystemExit(f"unsupported package archive type: {archive_type}")

    build = output["recipe"]["build"]["string"]
    version = package["version"]
    print(f"{target_name}-{version}-{build}{extension}")
    break
else:
    raise SystemExit(f"did not find rendered {target_name} output")
PY
)"

    rm -f "$render_json"
    printf '%s\n' "$linux64_dir/$package_file" >"$latest_app_record_file"
}

if [[ $# -lt 1 ]]; then
    printf 'usage: %s <standard|cache> [rattler-build-options...]\n' "${BASH_SOURCE[0]}" >&2
    exit 1
fi

mode="$1"
shift

mkdir -p "$channel_dir"

case "$mode" in
    standard)
        rattler-build build --recipe recipe -m recipe/variants.yaml --output-dir "$channel_dir" "$@"
        ;;
    cache)
        mkdir -p "$build_dir/ccache"
        export CCACHE_DIR="$build_dir/ccache"
        export CCACHE_BASEDIR="$repo_root"
        export CMAKE_C_COMPILER_LAUNCHER=ccache
        export CMAKE_CXX_COMPILER_LAUNCHER=ccache
        export CMAKE_ARGS="-DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache ${CMAKE_ARGS:-}"
        rattler-build build --no-build-id --recipe recipe -m recipe/variants.yaml --output-dir "$channel_dir" "$@"
        ;;
    *)
        printf 'unknown build mode: %s\n' "$mode" >&2
        exit 1
        ;;
esac

bash "$repo_root/scripts/index.sh" "$channel_dir"
record_built_app_package "$@"
