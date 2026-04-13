#!/usr/bin/env bash

set -euo pipefail

# Materialize the newest already-built app package into a normal directory tree.
#
# Flow: rattler-build produces a conda package in the local channel, then this
# script solves and installs that exact package into a plain directory tree under
# build/ so downstream packagers can work on files instead of on the archive
# itself.
#
# Input: the latest built app package from the local filesystem channel.
# Output: build/stage/prefix/ by default, or a custom destination passed as the
# first argument.
#
# This script always removes the target directory first to avoid stale files or
# overlap from previous runs.
#
# The actual prefix install is handled by py-rattler inside the Pixi task
# environment so the staged prefix is a normal directory, not a symlink-backed
# Pixi global environment.
#
# This is the shared handoff step for the AppImage, native Linux package, and
# Flatpak flows. It does not call rattler-build.

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/common.sh"
load_bundle_metadata

require_command() {
    if ! command -v "$1" >/dev/null 2>&1; then
        printf 'missing required command: %s\n' "$1" >&2
        exit 1
    fi
}

stage_dir="${1:-$default_stage_dir}"
cache_dir="$build_dir/rattler-cache"

# This creates the shared handoff directory used by the AppImage, native Linux,
# and Flatpak packaging flows.
require_command pixi
require_command python
require_channel_dir
package_path="$(latest_app_package)"
package_name="$bundle_conda_package_name"

printf 'staging package %s\n' "$(basename -- "$package_path")"
printf 'resetting target directory %s\n' "$stage_dir"

local_channel="$(channel_url)"

printf 'installing directly into %s with py-rattler...\n' "$stage_dir"
python "$repo_root/scripts/stage_prefix.py" "$stage_dir" "$cache_dir" "$package_path" "$package_name" "$local_channel"

printf 'staged prefix at %s\n' "$stage_dir"
