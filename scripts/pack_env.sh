#!/usr/bin/env bash

set -euo pipefail

# Create a Pixi environment pack for the newest built app package.
#
# Input: the newest built app package from the local filesystem channel.
# Output: build/dist/lichtfeld-studio-environment.tar
#
# This uses pixi-pack against a generated minimal manifest that resolves the app
# from the local channel. It is intentionally separate from the cleaned-prefix
# packaging flow used by AppImage, native Linux, and Flatpak.

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/common.sh"
load_bundle_metadata

mkdir -p "$dist_dir"
pack_workspace_dir="$build_dir/pack-workspace"
archive_path="$dist_dir/${bundle_conda_package_name}-environment.tar"
local_channel="$(channel_url)"

rm -f "$archive_path"
rm -rf "$pack_workspace_dir"
mkdir -p "$pack_workspace_dir"

cat > "$pack_workspace_dir/pixi.toml" <<EOF
[workspace]
name = "lfs-pack-workspace"
channels = ["$local_channel", "conda-forge"]
platforms = ["linux-64"]
requires-pixi = ">=0.66.0"

[dependencies]
${bundle_conda_package_name} = "*"
EOF

printf 'locking temporary pack workspace...\n'
pixi lock --manifest-path "$pack_workspace_dir/pixi.toml"

printf 'packing environment with pixi-pack...\n'
pixi-pack --output-file "$archive_path" --use-cache "$build_dir/pixi-pack-cache" "$pack_workspace_dir/pixi.toml"

printf 'wrote %s\n' "$archive_path"
