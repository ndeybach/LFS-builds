#!/usr/bin/env bash

set -euo pipefail

# Build portable packaging targets from a previously staged prefix.
#
# Targets:
#   appimage
#   native-linux
#   flatpak
#
# These targets consume the staged prefix from build/stage/prefix/. They use the
# cleaned runtime prefix by default and do not rerun rattler-build on their own.

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/common.sh"

require_command() {
    if ! command -v "$1" >/dev/null 2>&1; then
        printf 'missing required command: %s\n' "$1" >&2
        exit 1
    fi
}

have_command() {
    command -v "$1" >/dev/null 2>&1
}

run_with_spinner() {
    local label="$1"
    local pid=""
    local status=0
    local frames='|/-\\'
    local frame_index=0

    shift

    if [[ ! -t 1 ]]; then
        printf '%s\n' "$label"
        "$@"
        return
    fi

    "$@" &
    pid=$!

    while kill -0 "$pid" 2>/dev/null; do
        printf '\r[%c] %s' "${frames:frame_index++%${#frames}:1}" "$label"
        sleep 0.1
    done

    wait "$pid" || status=$?
    printf '\r'
    printf '%*s\r' $(( ${#label} + 4 )) ''
    return "$status"
}

render_icon_assets() {
    local source_prefix="$1"
    local icon_dir="$2"
    local svg_path="$icon_dir/${bundle_icon_name}.svg"
    local png_dir="$3"
    local png_path="$png_dir/${bundle_icon_name}.png"
    local svg_source="$(icon_source_path "$source_prefix")"
    local png_source="$(icon_png_source_path "$source_prefix")"

    mkdir -p "$icon_dir" "$png_dir"

    if [[ ! -f "$svg_source" ]]; then
        printf 'missing upstream icon asset: %s\n' "$svg_source" >&2
        exit 1
    fi

    if [[ ! -f "$png_source" ]]; then
        printf 'missing upstream icon asset: %s\n' "$png_source" >&2
        exit 1
    fi

    cp "$svg_source" "$svg_path"
    cp "$png_source" "$png_path"
}

xml_escape() {
    local value="$1"

    value="${value//&/&amp;}"
    value="${value//</&lt;}"
    value="${value//>/&gt;}"
    value="${value//\"/&quot;}"
    value="${value//\'/&apos;}"
    printf '%s\n' "$value"
}

yaml_quote() {
    local value="$1"

    value="${value//\'/\'\'}"
    printf "'%s'\n" "$value"
}

yaml_block_scalar() {
    local value="$1"
    local line=""

    printf '|\n'
    while IFS= read -r line || [[ -n "$line" ]]; do
        printf '  %s\n' "$line"
    done <<< "$value"
}

release_date_utc() {
    if [[ -n "${SOURCE_DATE_EPOCH:-}" ]]; then
        date -u -d "@${SOURCE_DATE_EPOCH}" +%F
        return
    fi

    date -u +%F
}

native_install_prefix() {
    printf '/opt/%s\n' "$bundle_native_package_name"
}

native_deb_arch() {
    case "$bundle_app_arch" in
        x86_64)
            printf 'amd64\n'
            ;;
        *)
            printf '%s\n' "$bundle_app_arch"
            ;;
    esac
}

native_rpm_arch() {
    printf '%s\n' "$bundle_app_arch"
}

write_desktop_entry() {
    local output_path="$1"

    mkdir -p "$(dirname -- "$output_path")"

    {
        printf '[Desktop Entry]\n'
        printf 'Type=Application\n'
        printf 'Name=%s\n' "$bundle_name"
        printf 'Comment=%s\n' "$bundle_desktop_comment"
        printf 'Exec=%s\n' "$bundle_executable"
        printf 'Icon=%s\n' "$bundle_icon_name"
        printf 'Categories=%s\n' "$bundle_desktop_categories"
        printf 'Keywords=%s\n' "$bundle_desktop_keywords"
        printf 'Terminal=false\n'
    } >"$output_path"
}

write_appimage_apprun() {
    local output_path="$1"
    local env_var=""

    mkdir -p "$(dirname -- "$output_path")"

    {
        printf '#!/usr/bin/env bash\n'
        printf '\n'
        printf 'set -euo pipefail\n'
        printf '\n'
        printf 'appdir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"\n'
        printf 'target_lib_dir="$appdir/usr/targets/%s/lib"\n' "$bundle_target_lib_subdir"

        for env_var in "${bundle_runtime_env[@]}"; do
            printf 'export %q\n' "$env_var"
        done

        printf 'export LD_LIBRARY_PATH="$appdir/usr/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"\n'
        printf 'if [[ -d "$target_lib_dir" ]]; then\n'
        printf '    export LD_LIBRARY_PATH="$target_lib_dir:$LD_LIBRARY_PATH"\n'
        printf 'fi\n'
        printf 'exec "$appdir/usr/bin/%s" "$@"\n' "$bundle_executable"
    } >"$output_path"

    chmod +x "$output_path"
}

write_metainfo_file() {
    local output_path="$1"
    local version="$2"
    local escaped_name="$(xml_escape "$bundle_name")"
    local escaped_summary="$(xml_escape "$bundle_summary")"
    local escaped_metadata_license="$(xml_escape "$bundle_metadata_license")"
    local escaped_project_license="$(xml_escape "$bundle_project_license")"
    local escaped_developer_id="$(xml_escape "$bundle_developer_id")"
    local escaped_developer_name="$(xml_escape "$bundle_developer_name")"
    local escaped_homepage_url="$(xml_escape "$bundle_homepage_url")"
    local escaped_bugtracker_url="$(xml_escape "$bundle_bugtracker_url")"
    local escaped_description_intro="$(xml_escape "$bundle_description_intro")"
    local escaped_description_details="$(xml_escape "$bundle_description_details")"
    local escaped_desktop_file="$(xml_escape "$bundle_desktop_file")"
    local escaped_app_id="$(xml_escape "$bundle_app_id")"
    local escaped_version="$(xml_escape "$version")"
    local escaped_release_date="$(xml_escape "$(release_date_utc)")"

    mkdir -p "$(dirname -- "$output_path")"

    {
        printf '<?xml version="1.0" encoding="UTF-8"?>\n'
        printf '<component type="desktop-application">\n'
        printf '  <id>%s</id>\n' "$escaped_app_id"
        printf '  <name>%s</name>\n' "$escaped_name"
        printf '  <summary>%s</summary>\n' "$escaped_summary"
        printf '  <metadata_license>%s</metadata_license>\n' "$escaped_metadata_license"
        printf '  <project_license>%s</project_license>\n' "$escaped_project_license"
        printf '  <developer id="%s">\n' "$escaped_developer_id"
        printf '    <name translate="no">%s</name>\n' "$escaped_developer_name"
        printf '  </developer>\n'
        printf '  <url type="homepage">%s</url>\n' "$escaped_homepage_url"
        printf '  <url type="bugtracker">%s</url>\n' "$escaped_bugtracker_url"
        printf '  <launchable type="desktop-id">%s</launchable>\n' "$escaped_desktop_file"
        printf '  <content_rating type="oars-1.1"/>\n'
        printf '  <releases>\n'
        printf '    <release version="%s" date="%s"/>\n' "$escaped_version" "$escaped_release_date"
        printf '  </releases>\n'
        printf '  <description>\n'
        printf '    <p>%s</p>\n' "$escaped_description_intro"
        printf '    <p>%s</p>\n' "$escaped_description_details"
        printf '  </description>\n'
        printf '</component>\n'
    } >"$output_path"
}

add_appimage_desktop_integration_keys() {
    local desktop_path="$1"
    local version="$2"

    {
        printf 'X-AppImage-Name=%s\n' "$bundle_name"
        printf 'X-AppImage-Version=%s\n' "$version"
        printf 'X-AppImage-Arch=%s\n' "$bundle_app_arch"
    } >>"$desktop_path"
}

native_deb_filename() {
    local version="$1"
    local release="$(native_package_release)"

    if [[ "$release" == "0" ]]; then
        printf '%s-linux-v%s_%s.deb\n' "$bundle_appimage_name" "$version" "$(native_deb_arch)"
        return
    fi

    printf '%s-linux-v%s-%s_%s.deb\n' "$bundle_appimage_name" "$version" "$release" "$(native_deb_arch)"
}

native_rpm_filename() {
    local version="$1"
    local release="$(native_package_release)"

    if [[ "$release" == "0" ]]; then
        printf '%s-linux-v%s.%s.rpm\n' "$bundle_appimage_name" "$version" "$(native_rpm_arch)"
        return
    fi

    printf '%s-linux-v%s-%s.%s.rpm\n' "$bundle_appimage_name" "$version" "$release" "$(native_rpm_arch)"
}

appimage_filename() {
    local version="$1"

    printf '%s-linux-v%s-%s.AppImage\n' "$bundle_appimage_name" "$version" "$bundle_app_arch"
}

flatpak_bundle_filename() {
    local version="$1"

    printf '%s-linux-v%s-%s.flatpak\n' "$bundle_appimage_name" "$version" "$bundle_app_arch"
}

arch_package_glob() {
    local version="$1"
    local release="$(native_package_release)"

    printf '%s-%s-%s-%s.pkg.tar.*\n' "$bundle_native_package_name" "$version" "$release" "$bundle_app_arch"
}

rename_arch_package_artifact() {
    local version="$1"
    local source_path="$2"
    local release="$(native_package_release)"
    local base_name="$(basename -- "$source_path")"
    local suffix="${base_name#${bundle_native_package_name}-${version}-${release}-${bundle_app_arch}}"
    local target_path=""

    if [[ "$release" == "0" ]]; then
        target_path="$dist_dir/${bundle_appimage_name}-linux-v${version}-${bundle_app_arch}${suffix}"
    else
        target_path="$dist_dir/${bundle_appimage_name}-linux-v${version}-${release}-${bundle_app_arch}${suffix}"
    fi

    if [[ "$source_path" != "$target_path" ]]; then
        mv "$source_path" "$target_path"
    fi
}

native_package_description() {
    printf '%s\n\n%s\n\n%s\n' "$bundle_summary" "$bundle_description_intro" "$bundle_description_details"
}

write_nfpm_config() {
    local output_path="$1"
    local version="$2"
    local arch="$3"
    local install_prefix="$4"

    {
        printf '# yaml-language-server: $schema=https://nfpm.goreleaser.com/schema.json\n\n'
        printf 'name: %s\n' "$(yaml_quote "$bundle_native_package_name")"
        printf 'arch: %s\n' "$(yaml_quote "$arch")"
        printf 'platform: linux\n'
        printf 'version: %s\n' "$(yaml_quote "$version")"
        printf 'version_schema: none\n'
        printf 'release: %s\n' "$(yaml_quote "$(native_package_release)")"
        printf 'section: graphics\n'
        printf 'priority: optional\n'
        printf 'maintainer: %s\n' "$(yaml_quote "$bundle_maintainer")"
        printf 'description: '
        yaml_block_scalar "$(native_package_description)"
        printf 'vendor: %s\n' "$(yaml_quote "$bundle_vendor")"
        printf 'homepage: %s\n' "$(yaml_quote "$bundle_homepage_url")"
        printf 'license: %s\n\n' "$(yaml_quote "$bundle_project_license")"
        printf 'contents:\n'
        printf '  - src: %s\n' "$(yaml_quote "$native_linux_root_dir$install_prefix/")"
        printf '    dst: %s\n' "$(yaml_quote "$install_prefix")"
        printf '    type: tree\n'
        printf '    expand: true\n\n'
        printf '  - src: %s\n' "$(yaml_quote "$native_linux_root_dir/usr/")"
        printf '    dst: /usr\n'
        printf '    type: tree\n'
        printf '    expand: true\n\n'
        printf 'deb:\n'
        printf '  compression: xz\n\n'
        printf 'rpm:\n'
        printf '  compression: zstd\n'
    } >"$output_path"
}

prune_export_noise() {
    local root_dir="$1"

    # Dependency prefixes bring a lot of unrelated desktop exports. Remove them
    # before installing the repo-owned desktop, metainfo, and icon assets.
    rm -rf "$root_dir/share/applications" "$root_dir/share/metainfo" "$root_dir/share/icons"
}

install_shared_exports() {
    local root_dir="$1"
    local source_prefix="$2"
    local version="$3"
    local applications_dir="$root_dir/share/applications"
    local metainfo_dir="$root_dir/share/metainfo"
    local scalable_icon_dir="$root_dir/share/icons/hicolor/scalable/apps"
    local png_icon_dir="$root_dir/share/icons/hicolor/256x256/apps"
    local metainfo_path="$metainfo_dir/$bundle_metainfo_file"
    local appdata_alias=""

    prune_export_noise "$root_dir"
    mkdir -p "$applications_dir" "$metainfo_dir"
    write_desktop_entry "$applications_dir/$bundle_desktop_file"
    write_metainfo_file "$metainfo_path" "$version"
    appdata_alias="${metainfo_path/.metainfo.xml/.appdata.xml}"
    if [[ "$appdata_alias" != "$metainfo_path" ]]; then
        cp "$metainfo_path" "$appdata_alias"
    fi
    render_icon_assets "$source_prefix" "$scalable_icon_dir" "$png_icon_dir"

    desktop-file-validate "$applications_dir/$bundle_desktop_file"
    appstreamcli validate --no-net "$metainfo_path"
}

download_appimagetool() {
    local tool_dir="$tools_dir/appimage"
    local tool_path="$tool_dir/appimagetool-x86_64.AppImage"

    mkdir -p "$tool_dir"

    if [[ ! -x "$tool_path" ]]; then
        require_command curl
        curl -L -o "$tool_path" "https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage"
        chmod +x "$tool_path"
    fi

    printf '%s\n' "$tool_path"
}

download_nfpm() {
    local tool_dir="$tools_dir/nfpm"
    local version="2.46.0"
    local archive_path="$tool_dir/nfpm_${version}_Linux_x86_64.tar.gz"
    local binary_path="$tool_dir/nfpm"

    mkdir -p "$tool_dir"

    if [[ ! -x "$binary_path" ]]; then
        require_command curl
        require_command tar
        curl -L -o "$archive_path" "https://github.com/goreleaser/nfpm/releases/download/v${version}/nfpm_${version}_Linux_x86_64.tar.gz"
        tar -xzf "$archive_path" -C "$tool_dir" nfpm
        chmod +x "$binary_path"
    fi

    printf '%s\n' "$binary_path"
}

write_native_launcher() {
    local launcher_path="$1"
    local env_var=""

    mkdir -p "$(dirname -- "$launcher_path")"

    {
        printf '#!/usr/bin/env bash\n'
        printf 'set -euo pipefail\n\n'
        printf 'app_root="%s"\n' "$(native_install_prefix)"
        printf 'target_lib_dir="$app_root/targets/%s/lib"\n' "$bundle_target_lib_subdir"

        for env_var in "${bundle_runtime_env[@]}"; do
            printf 'export %q\n' "$env_var"
        done

        printf 'export LD_LIBRARY_PATH="$app_root/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"\n'
        printf 'if [[ -d "$target_lib_dir" ]]; then\n'
        printf '    export LD_LIBRARY_PATH="$target_lib_dir:$LD_LIBRARY_PATH"\n'
        printf 'fi\n'
        printf 'exec "$app_root/bin/%s" "$@"\n' "$bundle_executable"
    } >"$launcher_path"

    chmod +x "$launcher_path"
}

write_flatpak_launcher() {
    local launcher_path="$1"
    local real_binary_name="$2"
    local env_var=""

    mkdir -p "$(dirname -- "$launcher_path")"

    {
        printf '#!/usr/bin/env bash\n'
        printf 'set -euo pipefail\n\n'
        printf 'app_root="/app"\n'
        printf 'target_lib_dir="$app_root/targets/%s/lib"\n' "$bundle_target_lib_subdir"

        for env_var in "${bundle_runtime_env[@]}"; do
            printf 'export %q\n' "$env_var"
        done

        printf 'if [[ -d "$target_lib_dir" ]]; then\n'
        printf '    export LD_LIBRARY_PATH="${LD_LIBRARY_PATH:+$LD_LIBRARY_PATH:}$target_lib_dir"\n'
        printf 'fi\n'
        printf 'exec "$app_root/bin/%s" "$@"\n' "$real_binary_name"
    } >"$launcher_path"

    chmod +x "$launcher_path"
}

prune_flatpak_runtime_owned_graphics_libs() {
    local root_dir="$1"
    local lib_dir="$root_dir/lib"
    local pattern=""

    if [[ ! -d "$lib_dir" ]]; then
        return
    fi

    # Keep the app self-contained where possible, but leave the GL/EGL loader
    # stack to the Flatpak runtime so it can bind to the mounted driver
    # extension correctly. Bundling these under /app/lib causes SDL/EGL startup
    # failures because they override the runtime-managed graphics path.
    for pattern in \
        'libEGL.so*' \
        'libGL.so*' \
        'libGLES*.so*' \
        'libGLX.so*' \
        'libGLdispatch.so*' \
        'libOpenGL.so*' \
        'libwayland-egl.so*'; do
        rm -f "$lib_dir"/$pattern
    done
}

prepare_native_root() {
    local package_prefix="$1"
    local version="$2"
    local install_prefix="$(native_install_prefix)"
    local app_root="$native_linux_root_dir$install_prefix"

    require_command desktop-file-validate
    require_command appstreamcli

    rm -rf "$native_linux_root_dir"
    mkdir -p "$app_root"
    cp -a "$package_prefix/." "$app_root/"

    mkdir -p "$native_linux_root_dir/usr/bin"
    write_native_launcher "$native_linux_root_dir/usr/bin/$bundle_executable"
    install_shared_exports "$native_linux_root_dir/usr" "$package_prefix" "$version"

    mkdir -p "$native_linux_root_dir/usr/share/licenses/$bundle_native_package_name"
    cp "$repo_root/LICENSE" "$native_linux_root_dir/usr/share/licenses/$bundle_native_package_name/LICENSE"
}

write_arch_pkgbuild() {
    local version="$1"
    local archive_name="$2"
    local archive_checksum="$3"
    local pkgbuild_path="$native_linux_arch_dir/PKGBUILD"

    mkdir -p "$native_linux_arch_dir"

    {
        printf 'pkgname=%s\n' "$bundle_native_package_name"
        printf 'pkgver=%s\n' "$version"
        printf 'pkgrel=%s\n' "$(native_package_release)"
        printf 'pkgdesc=%q\n' "$bundle_summary"
        printf 'arch=(%q)\n' "$bundle_app_arch"
        printf 'url=%q\n' "$bundle_homepage_url"
        printf 'license=(%q)\n' "$bundle_project_license"
        printf 'depends=(%q)\n' 'bash'
        printf 'options=(%q)\n' '!strip'
        printf 'source=(%q)\n' "$archive_name"
        printf 'sha256sums=(%q)\n\n' "$archive_checksum"
        printf 'package() {\n'
        printf '    tar -xf "$srcdir/%s" -C "$pkgdir"\n' "$archive_name"
        printf '}\n'
    } >"$pkgbuild_path"
}

prepare_arch_workspace() {
    local version="$1"
    local archive_name="${bundle_native_package_name}-${version}-$(native_package_release).archroot.tar"
    local archive_path="$native_linux_arch_dir/$archive_name"
    local archive_checksum=""

    rm -rf "$native_linux_arch_dir"
    mkdir -p "$native_linux_arch_dir"
    tar -C "$native_linux_root_dir" -cf "$archive_path" .
    archive_checksum="$(sha256sum "$archive_path" | cut -d' ' -f1)"
    write_arch_pkgbuild "$version" "$archive_name" "$archive_checksum"
}

prepare_appdir() {
    local package_prefix="$1"
    local version="$2"

    require_command desktop-file-validate
    require_command appstreamcli

    mkdir -p "$dist_dir"
    rm -rf "$appdir_dir"
    mkdir -p "$appdir_dir/usr"
    cp -a "$package_prefix/." "$appdir_dir/usr/"

    install_shared_exports "$appdir_dir/usr" "$package_prefix" "$version"

    write_appimage_apprun "$appdir_dir/AppRun"
    cp "$appdir_dir/usr/share/applications/$bundle_desktop_file" "$appdir_dir/$bundle_desktop_file"
    add_appimage_desktop_integration_keys "$appdir_dir/$bundle_desktop_file" "$version"
    cp "$appdir_dir/usr/share/icons/hicolor/256x256/apps/${bundle_icon_name}.png" "$appdir_dir/${bundle_icon_name}.png"
    ln -s "usr/share/icons/hicolor/256x256/apps/${bundle_icon_name}.png" "$appdir_dir/.DirIcon"

    if [[ ! -x "$appdir_dir/usr/bin/$bundle_executable" ]]; then
        printf 'missing staged executable: %s\n' "$appdir_dir/usr/bin/$bundle_executable" >&2
        exit 1
    fi
}

build_appimage() {
    local version="$1"
    local package_prefix="$2"
    local output_path="$dist_dir/$(appimage_filename "$version")"
    local tool_path=""

    prepare_appdir "$package_prefix" "$version"

    tool_path="$(download_appimagetool)"
    ARCH=x86_64 APPIMAGE_EXTRACT_AND_RUN=1 "$tool_path" "$appdir_dir" "$output_path"

    printf 'wrote %s\n' "$output_path"
}

build_native_linux() {
    local version="$1"
    local package_prefix="$2"
    local install_prefix="$(native_install_prefix)"
    local nfpm_path=""
    local nfpm_config=""
    local package_format=""
    local target_path=""
    local built_formats=(deb rpm)

    prepare_native_root "$package_prefix" "$version"

    nfpm_path="$(download_nfpm)"
    nfpm_config="$(mktemp)"
    mkdir -p "$dist_dir"
    rm -f "$dist_dir"/*.deb "$dist_dir"/*.rpm "$dist_dir"/*.pkg.tar.*

    package_format="deb"
    target_path="$dist_dir/$(native_deb_filename "$version")"
    write_nfpm_config "$nfpm_config" "$version" "$(native_deb_arch)" "$install_prefix"
    run_with_spinner "Packaging .deb" \
        "$nfpm_path" package --config "$nfpm_config" --packager "$package_format" --target "$target_path"

    package_format="rpm"
    target_path="$dist_dir/$(native_rpm_filename "$version")"
    write_nfpm_config "$nfpm_config" "$version" "$(native_rpm_arch)" "$install_prefix"
    run_with_spinner "Packaging .rpm" \
        "$nfpm_path" package --config "$nfpm_config" --packager "$package_format" --target "$target_path"

    rm -f "$nfpm_config"

    if have_command makepkg; then
        local arch_package_path=""

        prepare_arch_workspace "$version"
        (cd "$native_linux_arch_dir" && PKGDEST="$dist_dir" makepkg --force --clean --nodeps)
        for arch_package_path in "$dist_dir"/$(arch_package_glob "$version"); do
            if [[ -f "$arch_package_path" ]]; then
                rename_arch_package_artifact "$version" "$arch_package_path"
            fi
        done
        built_formats+=(archlinux)
    else
        printf 'skipping Arch package: `makepkg` is not available on this host\n' >&2
        printf 'install Arch packaging tooling (`pacman` / `base-devel`) if you want the true Arch package output\n' >&2
    fi

    printf 'wrote native packages (%s) under %s\n' "$(IFS=', '; printf '%s' "${built_formats[*]}")" "$dist_dir"
}

require_flatpak_runtime() {
    local ref="$1//$2"

    if ! flatpak info "$ref" >/dev/null 2>&1; then
        printf 'missing flatpak runtime: %s\n' "$ref" >&2
        printf 'install it with: flatpak install flathub %s\n' "$ref" >&2
        exit 1
    fi
}

build_flatpak() {
    local version="$1"
    local package_prefix="$2"
    local runtime_ref="${bundle_flatpak_runtime}//${bundle_flatpak_runtime_version}"
    local sdk_ref="${bundle_flatpak_sdk}//${bundle_flatpak_runtime_version}"
    local export_arch=""
    local bundle_path="$dist_dir/$(flatpak_bundle_filename "$version")"
    local finish_args=()
    local launcher_name="${bundle_executable}-flatpak-launcher"
    local env_var=""

    require_command flatpak
    require_command desktop-file-validate
    require_command appstreamcli
    require_flatpak_runtime "$bundle_flatpak_runtime" "$bundle_flatpak_runtime_version"
    require_flatpak_runtime "$bundle_flatpak_sdk" "$bundle_flatpak_runtime_version"

    export_arch="$(flatpak --default-arch)"

    rm -rf "$flatpak_build_dir" "$flatpak_repo_dir"
    mkdir -p "$dist_dir"

    flatpak build-init "$flatpak_build_dir" "$bundle_app_id" "$sdk_ref" "$runtime_ref" "$bundle_flatpak_branch"
    cp -a "$package_prefix/." "$flatpak_build_dir/files/"
    prune_flatpak_runtime_owned_graphics_libs "$flatpak_build_dir/files"
    install_shared_exports "$flatpak_build_dir/files" "$package_prefix" "$version"

    if [[ ! -x "$flatpak_build_dir/files/bin/$bundle_executable" ]]; then
        printf 'missing staged executable: %s\n' "$flatpak_build_dir/files/bin/$bundle_executable" >&2
        exit 1
    fi

    write_flatpak_launcher "$flatpak_build_dir/files/bin/$launcher_name" "$bundle_executable"

    finish_args=(
        --command="$launcher_name"
        --share=ipc
        --socket=wayland
        --socket=fallback-x11
        --device=all
        --filesystem=home
        --filesystem=/media
        --filesystem=/run/media
        --filesystem=/mnt
        --filesystem=xdg-run/gvfs
    )

    for env_var in "${bundle_runtime_env[@]}"; do
        finish_args+=("--env=$env_var")
    done

    flatpak build-finish "${finish_args[@]}" "$flatpak_build_dir"

    flatpak build-export --arch="$export_arch" --update-appstream "$flatpak_repo_dir" "$flatpak_build_dir" "$bundle_flatpak_branch"
    flatpak build-bundle "$flatpak_repo_dir" "$bundle_path" "$bundle_app_id" "$bundle_flatpak_branch"

    printf 'wrote %s\n' "$bundle_path"
}

main() {
    local target=""
    local package_prefix=""

    if [[ $# -lt 1 ]]; then
        printf 'usage: %s <appimage|native-linux|flatpak>\n' "${BASH_SOURCE[0]}" >&2
        exit 1
    fi

    target="$1"
    shift
    load_bundle_metadata
    parse_clean_prefix_flag "$@"
    package_prefix="$(prepare_runtime_prefix)"

    case "$target" in
        appimage)
            build_appimage "$(latest_app_artifact_version)" "$package_prefix"
            ;;
        native-linux)
            build_native_linux "$(latest_app_artifact_version)" "$package_prefix"
            ;;
        flatpak)
            build_flatpak "$(latest_app_artifact_version)" "$package_prefix"
            ;;
        *)
            printf 'unknown package target: %s\n' "$target" >&2
            exit 1
            ;;
    esac
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
