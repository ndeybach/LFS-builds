# LFS-builds

Build scripts and package maker for [LichtFeld Studio](https://github.com/MrNeRF/LichtFeld-Studio) for Linux.

Trying to make it as easy as possible for anyone to use it on any Linux distro that has a working Nvidia GPU and driver.

## Quick start

<details>
<summary>Install pixi first (if not already installed)</summary>

```bash
curl -fsSL https://pixi.sh/install.sh | sh
```

See <https://pixi.sh/latest/installation/> for alternatives. This repo expects Pixi 0.66.0 or newer.

</details>

Build everything and produce all packaging outputs:

```bash
pixi run e2e
```

That single command builds LFS via a conda package, stages the runtime prefix, and produces an **AppImage**, `.deb`, `.rpm`, and **Flatpak** bundle under `build/dist/`.

## Output packages

All artifacts / packages are written to `build/dist/`:

| Format   | Filename                                             |
| -------- | ---------------------------------------------------- |
| AppImage | `LichtFeld-Studio-linux-v<version>-x86_64.AppImage`  |
| DEB      | `LichtFeld-Studio-linux-v<version>_amd64.deb`        |
| RPM      | `LichtFeld-Studio-linux-v<version>.x86_64.rpm`       |
| Arch     | `LichtFeld-Studio-linux-v<version>-x86_64.pkg.tar.*` |
| Flatpak  | `LichtFeld-Studio-linux-v<version>-x86_64.flatpak`   |

When `recipe/recipe.yaml` sets `git_rev`, versions become `X.Y.Z-nightly+g<sha>`.

## Configuring the build

You should not need to modify these fields for a normal build.

But if you want to target / build a specific version, the build is driven by `recipe/recipe.yaml`. The two fields most people will touch are at the top of the `context:` section:

```yaml
context:
  version: "0.5.1"       # upstream release tag to build
  git_rev: ""            # leave empty for a tagged release
```

- **Tagged release** (default): set `version` to the desired release (e.g. `"0.5.1"`) and leave `git_rev` empty. The build fetches the matching `v0.5.1` tag from upstream.
- **Nightly / specific commit**: set `git_rev` to a full commit hash. The build clones that commit instead, and artifact filenames automatically become `X.Y.Z-nightly+g<sha>`.

Other context fields control CUDA arch targets, optional codec extensions, and the build number. They should not need changing for a normal build.

## Repository layout

```
recipe/          rattler-build recipe and source patches
scripts/         task entrypoints for pixi run
packaging/       shared metadata (bundle-metadata.toml) and target-specific notes
build/           generated channels, staged prefixes, and output artifacts (gitignored)
plans/           local scratch space (gitignored)
```

## License

This build repository is licensed under the [MIT License](LICENSE).

LichtFeld Studio itself is licensed under [GPL-3.0-or-later](https://github.com/MrNeRF/LichtFeld-Studio/blob/master/LICENSE). The packaging scripts and metadata in this repo do not alter the upstream license.

## Acknowledgements

- [LichtFeld Studio](https://github.com/MrNeRF/LichtFeld-Studio) by the LichtFeld Studio contributors
- [Pixi](https://github.com/prefix-dev/pixi/) and [rattler-build](https://github.com/prefix-dev/rattler-build) by prefix.dev and contributors.
- [nfpm](https://github.com/goreleaser/nfpm) by GoReleaser and contributors.
- [appimagetool](https://github.com/AppImage/appimagetool) by the AppImage project
- [Flatpak](https://flatpak.org) and the [Freedesktop SDK](https://gitlab.com/nickvdl/freedesktop-sdk)

---

## Additional details

<details>
<summary>Individual tasks that can be ran</summary>

### Packaging tasks

| Task                          | What it does                                                       |
| ----------------------------- | ------------------------------------------------------------------ |
| `pixi run e2e`                | Full flow: build, stage, clean, then produce all packaging outputs |
| `pixi run bundle_prep`        | Build with cache, stage, and clean the runtime prefix              |
| `pixi run build_appimage`     | AppImage only                                                      |
| `pixi run build_native_linux` | `.deb` + `.rpm`, plus Arch when `makepkg` is available             |
| `pixi run build_flatpak`      | Flatpak bundle                                                     |

All packaging tasks use the cleaned runtime prefix by default. Pass `--no-clean-prefix` to use the raw staged prefix instead.

### Build tasks

| Task                              | Description                                                     |
| --------------------------------- | --------------------------------------------------------------- |
| `pixi run build`                  | Standard rattler-build into `build/rattler_build_outputs/`      |
| `pixi run build_w_cache`          | With ccache and `--no-build-id`                                 |
| `pixi run stage_prefix [path]`    | Install built package into a prefix with py-rattler             |
| `pixi run cleanup_runtime_prefix` | Rebuild `build/stage/runtime-prefix/` with shared cleanup rules |
| `pixi run pack_env`               | Pixi-pack environment tarball (outside the verified CUDA flow)  |

### Maintenance tasks

| Task                    | Description                                                         |
| ----------------------- | ------------------------------------------------------------------- |
| `pixi run info`         | Show repo-local build and packaging paths                           |
| `pixi run index [path]` | Reindex the local channel, a filesystem path, or an `s3://` channel |

</details>

---

<details>
<summary>Developer reference</summary>

### Pipeline flow

```
rattler-build
  -> 1) conda package in build/rattler_build_outputs/
  -> 2) staged prefix in build/stage/prefix/
  -> 3) cleaned runtime prefix in build/stage/runtime-prefix/
  -> 4) packaging targets (AppImage, native Linux, Flatpak)
```

Packaging tasks reuse existing build outputs. They do not rerun rattler-build unless you explicitly rerun the earlier build steps.

### Metadata

All shared packaging identity, descriptions, URLs, licenses, and runtime environment come from `packaging/common/bundle-metadata.toml`. Desktop entries, AppStream metainfo, and launcher scripts are generated at packaging time from that file plus the resolved built version.

Compatibility-sensitive fields (`app_id`, `desktop_file`, `metainfo_file`, `icon_name`) are grouped at the top of that file with an explicit warning comment ! Changing those changes the installed application identity across respective or all packaging targets.

### Versioning

- Artifact versions come from the built conda package filename.
- Native package release numbers derive from the recipe `build_number` plus an optional `native_package_release_offset` in `bundle-metadata.toml`. Artifact filenames omit the release suffix when the computed release is `0`.

### Flatpak notes

- Uses the Freedesktop 24.08 runtime with runtime-managed GL/NVIDIA extensions.
- The launcher preserves the runtime GL/EGL search order and only appends the CUDA target lib directory.
- Runtime-owned GL/EGL loader libraries are excluded from the payload.
- The sandbox grants `--device=all` plus broad filesystem access for workstation workflows.
- Single-file `.flatpak` bundles do not include AppStream catalog data. For rich storefront metadata, distribute or install from a Flatpak repo should be used instead.

### Other notes

- Recipe is Linux-only currently. Windows support would need platform-specific work but could be done with nfpm.
- Icons are sourced from the staged app assets at packaging time; the repo does not store duplicate copies.

</details>
