# AppImage

## Usage

```bash
pixi run build_appimage
```

Pass `--no-clean-prefix` to use the raw staged prefix instead of the cleaned one.

## Flow

1. Reuse `build/stage/runtime-prefix/` (or raw prefix if opted out)
2. Create `build/AppDir/` with the staged runtime
3. Generate `AppRun`, desktop entry, AppStream metadata, and icons from `packaging/common/bundle-metadata.toml`
4. Run `appimagetool`
5. Write `build/dist/LichtFeld-Studio-linux-v<version>-x86_64.AppImage`

## Notes

- `AppRun` is generated at packaging time, not stored as a static template. Runtime environment variables come from the `runtime_env` list in `bundle-metadata.toml`.
- The root desktop file includes the `X-AppImage-Name`, `X-AppImage-Version`, and `X-AppImage-Arch` keys expected by AppImage tooling.
- AppStream metadata is embedded under `usr/share/metainfo/`. Whether a given AppImage frontend surfaces it is up to that frontend.
