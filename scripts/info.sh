#!/usr/bin/env bash

set -euo pipefail

# Print the repo-local paths used by the other task scripts.
#
# This is purely informational and does not build, stage, or package anything.

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/common.sh"
load_bundle_metadata

print_row() {
    printf '  %-14s %s\n' "$1" "$2"
}

latest_package='none'
channel_state='missing'

if [[ -d "$channel_dir" ]]; then
    channel_state='present'
    latest_package="$(latest_app_package 2>/dev/null || true)"
    latest_package="${latest_package:-none}"
fi

printf 'LFS-builds Info\n'
printf '\n'
printf 'Workspace\n'
print_row 'repo root' "$repo_root"
print_row 'recipe dir' "$repo_root/recipe"
print_row 'build dir' "$build_dir"

printf '\n'
printf 'Artifacts\n'
print_row 'channel dir' "$channel_dir"
print_row 'channel' "$channel_state"
print_row 'dist dir' "$dist_dir"
print_row 'stage dir' "$default_stage_dir"
print_row 'appdir dir' "$appdir_dir"

printf '\n'
printf 'Resolved\n'
print_row 'local channel' "$(channel_url)"
print_row 'latest pkg' "$latest_package"
