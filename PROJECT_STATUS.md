# TassVE Emulator - Project Status

**Emulator workbench: COMPLETE (v1.1.0).**

ROM work now continues exclusively in [tassve-rom](https://github.com/Un920/tassve-rom) (M3 complete, next step Milestone 4.1).

| Milestone | Status |
| --- | --- |
| M1 Foundation | Complete |
| M2.1 Workbench shell, console control | Complete |
| M2.2 VNC display stream, touch, screenshots | Complete |
| M2.3 Telemetry, Logcat, checkpoints | Complete |
| M2.4 Multi-ROM slots | Complete |
| Final Polish and v1.0.0 portable release | Complete |
| Performance Optimization Pass (v1.1.0) | Complete |

## Verification (v1.1.0)

`flutter analyze`: 0 issues. `flutter test`: 59/59 pass. `flutter build windows --release`: OK. Portable `.exe` smoke test against live `tassve_kk_mod`: OK (`ORPHAN_EMU=NONE`).

## Measured Performance Ceiling (QEMU1 ARM TCG, `tassve_kk_mod`)

- Peak continuous drag: `28.44` VNC fps / `27.94` SurfaceFlinger fps (`iv_ms p50 = 33.9 ms`, `p95 = 66.9 ms`, `100%` single-core TCG saturation).
- Pixel unpack (full `240x320`): `0.5544 ms` (`rgbx32_byte`) → `0.1857 ms` (`rgb565_lut`, `3.0x` faster AOT) / `0.1326 ms` (`rgbx32_u32`, `4.2x`).
- Wire payload: `43.8–56.8 KB/frame` (`rgbx32`) → `19.5–25.3 KB/frame` (`rgb565`, `-55%`).
- `-gpu` empirical check: `host` (`31.07` SF fps) and `swiftshader_indirect` (`40.72` SF fps) render `0/153600` non-zero VNC bytes (100% black); `angle_indirect` fails GLES init; `off` remains mandatory for visible VNC frames.
- Direct `/dev/graphics/fb0` check: `41.86 ms/frame` guest-local (`23.9` fps max), `187.39 ms/frame` over `adb shell` (`5.3` fps).
- Telemetry (`TelemetryService`): already uses a single persistent `adb shell` loop with `cat /proc/meminfo` (empirically faster than `mksh` `while read`).

## Layout

- `emulator-ui/` Flutter Windows app and tests
- `scripts/` `launch_emu.ps1`, `stop_emu.ps1`, `checkpoint_avd.ps1` (used by the app)
- `assets/` README assets

Shared external folder `..\artifacts\` holds the legacy SDK, AVDs, checkpoints, and screenshots (never in Git).