# TassVE Workbench (`emulator-ui`)

Material 3 Windows desktop workbench for the Samsung Galaxy Mini Plus (`GT-S5570I` / `tassve`) Android 4.0.4 (API 15) emulator.

## Run

From `emulator-ui/`:

```powershell
flutter run -d windows
```

## Verify

```powershell
flutter analyze
flutter test
flutter build windows --debug
```

## Milestone Scope

- **M2.1 (current):** Material 3 workbench shell, Dark/Light + accent hex theme engine, emulator lifecycle (`launch_emu.ps1` / `stop_emu.ps1`), and authenticated QEMU1 console control plane with all 6 hardware buttons.
- **M2.2 (next):** Live RGB565 `/dev/graphics/fb0` screen streaming, click/drag touch input, and 1-click screenshot.
- **M2.3 (planned):** Live CPU/RAM/storage telemetry, `logcat` streaming, and checkpoint manager UI.
