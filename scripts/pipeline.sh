#!/usr/bin/env bash

set -euo pipefail

# Run the higher-level local workflows.
#
# Modes:
#   bundle_prep  build with cache, stage the prefix, and prepare the cleaned
#                runtime prefix by default
#   e2e          bundle_prep plus all packaging outputs
#
# Pass --no-clean-prefix to keep using the raw staged prefix.

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

if [[ $# -lt 1 ]]; then
    printf 'usage: %s <bundle_prep|e2e> [--no-clean-prefix]\n' "${BASH_SOURCE[0]}" >&2
    exit 1
fi

mode="$1"
shift

case "$mode" in
    bundle_prep)
        skip_cleanup=0
        if [[ $# -gt 0 ]]; then
            if [[ "$1" == "--no-clean-prefix" ]]; then
                skip_cleanup=1
                shift
            else
                printf 'unknown argument: %s\n' "$1" >&2
                exit 1
            fi
        fi
        bash "$script_dir/build.sh" cache
        bash "$script_dir/stage_prefix.sh"
        if [[ $skip_cleanup -eq 0 ]]; then
            bash "$script_dir/cleanup_runtime_prefix.sh"
        fi
        ;;
    e2e)
        bash "$script_dir/pipeline.sh" bundle_prep "$@"
        bash "$script_dir/package_target.sh" appimage "$@"
        bash "$script_dir/package_target.sh" native-linux "$@"
        bash "$script_dir/package_target.sh" flatpak "$@"
        ;;
    *)
        printf 'unknown pipeline mode: %s\n' "$mode" >&2
        exit 1
        ;;
esac
