# TassVE Emulator - Project Status

**Emulator workbench: COMPLETE (v1.0.0).**

ROM work now continues exclusively in [tassve-rom](https://github.com/Un920/tassve-rom) (M3 complete, next step Milestone 4.1).

| Milestone | Status |
| --- | --- |
| M1 Foundation | Complete |
| M2.1 Workbench shell, console control | Complete |
| M2.2 VNC display stream, touch, screenshots | Complete |
| M2.3 Telemetry, Logcat, checkpoints | Complete |
| M2.4 Multi-ROM slots | Complete |
| Final Polish and v1.0.0 portable release | Complete |

## Verification (v1.0.0)

`flutter analyze`: 0 issues. `flutter test`: all pass. `flutter build windows --release`: OK. Portable `.exe` smoke test from the release folder: OK.

## Layout

- `emulator-ui/` Flutter Windows app and tests
- `scripts/` `launch_emu.ps1`, `stop_emu.ps1`, `checkpoint_avd.ps1` (used by the app)
- `assets/` README assets

Shared external folder `..\artifacts\` holds the legacy SDK, AVDs, checkpoints, and screenshots (never in Git).