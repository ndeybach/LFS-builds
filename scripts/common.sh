#!/usr/bin/env bash

set -euo pipefail

# Shared helpers for all pixi task scripts.
#
# This file defines the repo-relative paths used by local builds and the helper
# functions that locate the latest built package. Importing this file does not
# build anything by itself.

# Centralize repository-relative paths so every task script agrees on where
# local channels, staged prefixes, and bundle artifacts live.
repo_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
build_dir="$repo_root/build"
channel_dir="$build_dir/rattler_build_outputs"
linux64_dir="$channel_dir/linux-64"
latest_app_record_file="$build_dir/latest-app-package.txt"
dist_dir="$build_dir/dist"
appdir_dir="$build_dir/AppDir"
default_stage_dir="$build_dir/stage/prefix"
clean_stage_dir="$build_dir/stage/runtime-prefix"
tools_dir="$build_dir/tools"
native_linux_dir="$build_dir/native-linux"
native_linux_root_dir="$native_linux_dir/root"
native_linux_arch_dir="$native_linux_dir/arch"
flatpak_dir="$build_dir/flatpak"
flatpak_build_dir="$flatpak_dir/build-dir"
flatpak_repo_dir="$flatpak_dir/repo"
bundle_metadata_file="$repo_root/packaging/common/bundle-metadata.toml"
recipe_file="$repo_root/recipe/recipe.yaml"

bundle_app_id=""
bundle_conda_package_name=""
bundle_native_package_name=""
bundle_name=""
bundle_summary=""
bundle_desktop_comment=""
bundle_description_intro=""
bundle_description_details=""
bundle_executable=""
bundle_desktop_file=""
bundle_metainfo_file=""
bundle_icon_name=""
bundle_appimage_name=""
bundle_metadata_license=""
bundle_project_license=""
bundle_homepage_url=""
bundle_bugtracker_url=""
bundle_developer_id=""
bundle_developer_name=""
bundle_maintainer=""
bundle_vendor=""
bundle_desktop_categories=""
bundle_desktop_keywords=""
bundle_app_arch=""
bundle_target_lib_subdir=""
bundle_native_package_release_offset=""
bundle_flatpak_runtime=""
bundle_flatpak_runtime_version=""
bundle_flatpak_sdk=""
bundle_flatpak_branch=""
bundle_icon_svg_relpath=""
bundle_icon_png_relpath=""
bundle_runtime_env=()
use_clean_prefix=1

require_channel_dir() {
    if [[ ! -d "$channel_dir" ]]; then
        printf 'missing build output: %s\n' "$channel_dir" >&2
        exit 1
    fi
}

require_stage_dir_path() {
    local stage_path="${1:-$default_stage_dir}"

    if [[ ! -d "$stage_path" ]]; then
        printf 'missing staged prefix: %s\n' "$stage_path" >&2
        printf 'run `pixi run bundle_prep` first\n' >&2
        exit 1
    fi
}

latest_app_package() {
    # Prefer the exact app artifact recorded by the most recent local build.
    # Fall back to mtime only for older flows that predate the build record.
    local candidates=()
    local recorded_package=""

    if [[ -f "$latest_app_record_file" ]]; then
        recorded_package="$(<"$latest_app_record_file")"
        if [[ -n "$recorded_package" && -f "$recorded_package" ]]; then
            printf '%s\n' "$recorded_package"
            return
        fi
    fi

    if [[ -d "$linux64_dir" ]]; then
        mapfile -t candidates < <(ls -1t "$linux64_dir"/"$bundle_conda_package_name"-[0-9]*.conda "$linux64_dir"/"$bundle_conda_package_name"-[0-9]*.tar.bz2 2>/dev/null || true)
    fi

    if [[ ${#candidates[@]} -eq 0 ]]; then
        printf 'no built %s package found in %s\n' "$bundle_conda_package_name" "$linux64_dir" >&2
        exit 1
    fi

    printf '%s\n' "${candidates[0]}"
}

channel_url() {
    printf 'file://%s\n' "$channel_dir"
}

recipe_context_string() {
    local key="$1"
    local value=""

    value="$(sed -n "s/^  ${key}: \"\(.*\)\"$/\1/p" "$recipe_file" | sed -n '1p')"
    printf '%s\n' "$value"
}

recipe_context_number() {
    local key="$1"
    local value=""

    value="$(sed -n "s/^  ${key}: \([0-9][0-9]*\)$/\1/p" "$recipe_file" | sed -n '1p')"
    if [[ -z "$value" ]]; then
        printf 'missing numeric recipe key: %s\n' "$key" >&2
        exit 1
    fi

    printf '%s\n' "$value"
}

metadata_string() {
    local key="$1"
    local value=""

    value="$(python - "$bundle_metadata_file" "$key" <<'PY'
import sys
import tomllib

path, key = sys.argv[1], sys.argv[2]
with open(path, 'rb') as fh:
    data = tomllib.load(fh)

value = data.get(key, '')
if not isinstance(value, str):
    raise SystemExit(f'metadata key is not a string: {key}')

print(value)
PY
)"

    if [[ -z "$value" ]]; then
        printf 'missing metadata key: %s\n' "$key" >&2
        exit 1
    fi

    printf '%s\n' "$value"
}

metadata_list() {
    local key="$1"

    python - "$bundle_metadata_file" "$key" <<'PY'
import sys
import tomllib

path, key = sys.argv[1], sys.argv[2]
with open(path, 'rb') as fh:
    data = tomllib.load(fh)

value = data.get(key, [])
if not isinstance(value, list):
    raise SystemExit(f'metadata key is not a list: {key}')

for entry in value:
    if not isinstance(entry, str):
        raise SystemExit(f'metadata list entry is not a string: {key}')
    print(entry)
PY
}

load_bundle_metadata() {
    local entry=""

    bundle_app_id="$(metadata_string app_id)"
    bundle_conda_package_name="$(metadata_string conda_package_name)"
    bundle_native_package_name="$(metadata_string native_package_name)"
    bundle_name="$(metadata_string name)"
    bundle_summary="$(metadata_string summary)"
    bundle_desktop_comment="$(metadata_string desktop_comment)"
    bundle_description_intro="$(metadata_string description_intro)"
    bundle_description_details="$(metadata_string description_details)"
    bundle_executable="$(metadata_string executable)"
    bundle_desktop_file="$(metadata_string desktop_file)"
    bundle_metainfo_file="$(metadata_string metainfo_file)"
    bundle_icon_name="$(metadata_string icon_name)"
    bundle_appimage_name="$(metadata_string appimage_name)"
    bundle_metadata_license="$(metadata_string metadata_license)"
    bundle_project_license="$(metadata_string project_license)"
    bundle_homepage_url="$(metadata_string homepage_url)"
    bundle_bugtracker_url="$(metadata_string bugtracker_url)"
    bundle_developer_id="$(metadata_string developer_id)"
    bundle_developer_name="$(metadata_string developer_name)"
    bundle_maintainer="$(metadata_string maintainer)"
    bundle_vendor="$(metadata_string vendor)"
    bundle_desktop_categories="$(metadata_string desktop_categories)"
    bundle_desktop_keywords="$(metadata_string desktop_keywords)"
    bundle_app_arch="$(metadata_string app_arch)"
    bundle_target_lib_subdir="$(metadata_string target_lib_subdir)"
    bundle_native_package_release_offset="$(metadata_string native_package_release_offset)"
    bundle_flatpak_runtime="$(metadata_string flatpak_runtime)"
    bundle_flatpak_runtime_version="$(metadata_string flatpak_runtime_version)"
    bundle_flatpak_sdk="$(metadata_string flatpak_sdk)"
    bundle_flatpak_branch="$(metadata_string flatpak_branch)"
    bundle_icon_svg_relpath="$(metadata_string icon_svg_relpath)"
    bundle_icon_png_relpath="$(metadata_string icon_png_relpath)"

    bundle_runtime_env=()

    while IFS= read -r entry; do
        if [[ -n "$entry" ]]; then
            bundle_runtime_env+=("$entry")
        fi
    done < <(metadata_list runtime_env)
}

native_package_release() {
    local base_build_number="$(recipe_context_number build_number)"

    printf '%s\n' "$(( base_build_number + bundle_native_package_release_offset ))"
}

icon_source_path() {
    local prefix_root="${1:-$default_stage_dir}"

    printf '%s\n' "$prefix_root/$bundle_icon_svg_relpath"
}

icon_png_source_path() {
    local prefix_root="${1:-$default_stage_dir}"

    printf '%s\n' "$prefix_root/$bundle_icon_png_relpath"
}

latest_app_version() {
    local package_name
    local stem

    package_name="$(basename -- "$(latest_app_package)")"
    stem="${package_name%.conda}"
    stem="${stem%.tar.bz2}"
    stem="${stem#${bundle_conda_package_name}-}"
    printf '%s\n' "${stem%-*}"
}

latest_app_artifact_version() {
    local version=""
    local git_rev=""
    local short_rev=""

    version="$(latest_app_version)"
    git_rev="$(recipe_context_string git_rev)"

    if [[ -z "$git_rev" ]]; then
        printf '%s\n' "$version"
        return
    fi

    short_rev="${git_rev:0:7}"
    printf '%s-nightly+g%s\n' "$version" "$short_rev"
}

latest_app_spec() {
    local package_name
    local stem
    local version
    local build

    package_name="$(basename -- "$(latest_app_package)")"
    stem="${package_name%.conda}"
    stem="${stem%.tar.bz2}"
    stem="${stem#${bundle_conda_package_name}-}"
    version="${stem%-*}"
    build="${stem##*-}"

    printf '%s=%s=%s\n' "$bundle_conda_package_name" "$version" "$build"
}

parse_clean_prefix_flag() {
    use_clean_prefix=1

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --no-clean-prefix)
                use_clean_prefix=0
                shift
                ;;
            *)
                printf 'unknown argument: %s\n' "$1" >&2
                exit 1
                ;;
        esac
    done
}

prepare_runtime_prefix() {
    require_stage_dir_path "$default_stage_dir"

    if [[ $use_clean_prefix -eq 0 ]]; then
        printf '%s\n' "$default_stage_dir"
        return
    fi

    if [[ -f "$clean_stage_dir/.cleanup-stamp" && "$clean_stage_dir/.cleanup-stamp" -nt "$default_stage_dir" && "$clean_stage_dir/.cleanup-stamp" -nt "$repo_root/scripts/cleanup_runtime_prefix.sh" ]]; then
        printf '%s\n' "$clean_stage_dir"
        return
    fi

    bash "$repo_root/scripts/cleanup_runtime_prefix.sh"
    printf '%s\n' "$clean_stage_dir"
}
