#!/usr/bin/env bash

set -euo pipefail

# Index a conda channel with rattler-index.
#
# Default behavior: index this repo's local channel at
# build/rattler_build_outputs/.
#
# Optional first argument:
# - local filesystem path: index it with `rattler-index fs`
# - `s3://...` URL: index it with `rattler-index s3`
#
# This script never triggers a package build.

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/common.sh"

target="${1:-$channel_dir}"

if [[ $# -gt 0 ]]; then
    shift
fi

if [[ "$target" == s3://* ]]; then
    rattler-index s3 "$target" "$@"
    exit 0
fi

if [[ ! -d "$target" ]]; then
    printf 'missing channel directory: %s\n' "$target" >&2
    exit 1
fi

# Overwritten package files keep the same filename, and `rattler-index fs` will
# otherwise preserve stale hashes from the previous repodata.
rm -f "$target"/linux-64/repodata.json "$target"/linux-64/repodata.json.bz2 "$target"/linux-64/repodata.json.zst
rm -f "$target"/noarch/repodata.json "$target"/noarch/repodata.json.bz2 "$target"/noarch/repodata.json.zst

rattler-index fs "$target" "$@"
