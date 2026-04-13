# Native Linux Packages

## Usage

```bash
pixi run build_native_linux
```

Pass `--no-clean-prefix` to use the raw staged prefix instead of the cleaned one.

## Flow

1. Reuse `build/stage/runtime-prefix/` (or raw prefix if opted out)
2. Copy the cleaned runtime under `/opt/lichtfeld-studio`
3. Generate launcher, desktop entry, AppStream metadata, icons, and license tree from `packaging/common/bundle-metadata.toml`
4. Package `.deb` and `.rpm` with `nfpm`
5. If `makepkg` is available, generate a `PKGBUILD` and build the Arch package
6. Collect outputs in `build/dist/`

## Output filenames

| Format | Example |
|--------|---------|
| DEB | `LichtFeld-Studio-linux-v0.5.1_amd64.deb` |
| RPM | `LichtFeld-Studio-linux-v0.5.1.x86_64.rpm` |
| Arch | `LichtFeld-Studio-linux-v0.5.1-x86_64.pkg.tar.zst` |

DEB uses `amd64` and RPM uses `x86_64` per distro convention.

When the computed release (from recipe `build_number` + optional offset) is non-zero, it is inserted before the architecture suffix.

## Notes

- Artifact filenames follow the shared `LichtFeld-Studio-linux-...` family. Internal package metadata uses distro-native conventions (`lichtfeld-studio` as the package name).
- `nfpm` is downloaded automatically into `build/tools/nfpm/`.
- Arch packaging is optional and only runs when `makepkg` is present on the host.
