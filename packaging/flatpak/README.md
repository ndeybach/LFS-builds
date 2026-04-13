# Flatpak

## Usage

```bash
pixi run build_flatpak
```

Pass `--no-clean-prefix` to use the raw staged prefix instead of the cleaned one.

## Flow

1. Reuse `build/stage/runtime-prefix/` (or raw prefix if opted out)
2. Initialize a Flatpak build directory and copy the staged runtime into it
3. Remove runtime-owned GL/EGL loader libraries so the Flatpak runtime manages graphics
4. Generate desktop entry, AppStream metadata, and icons from `packaging/common/bundle-metadata.toml`
5. Install a Flatpak-specific launcher that preserves the runtime GL/EGL search order
6. Finish the sandbox with workstation-oriented permissions
7. Export to a local repo and generate `build/dist/LichtFeld-Studio-linux-v<version>.flatpak`

## Sandbox permissions

| Permission | Reason |
|------------|--------|
| `--share=ipc` | X11 shared memory |
| `--socket=wayland`, `--socket=fallback-x11` | Display access |
| `--device=all` | NVIDIA/CUDA device access |
| `--filesystem=home,/media,/run/media,/mnt,xdg-run/gvfs` | Workstation file access |

Runtime: `org.freedesktop.Platform//24.08` / `org.freedesktop.Sdk//24.08`.

## Notes

- The payload excludes `libEGL`, `libGL`, `libGLX`, `libGLdispatch`, `libOpenGL`, and `libwayland-egl`. These must come from the Flatpak runtime so the mounted driver extension works correctly.
- Single-file `.flatpak` bundles do not carry AppStream catalog data. For rich storefront metadata in Discover or GNOME Software, distribute the Flatpak repo instead.
- CUDA driver edge cases depend on what Flatpak runtime extensions exist upstream.
