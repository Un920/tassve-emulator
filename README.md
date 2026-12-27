<p align="center"><img src="assets/flutter-logo.svg" width="140" alt="Built with Flutter" /></p>

<h1 align="center">TassVE Emulator</h1>

<p align="center">
  <img alt="Flutter" src="https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white" />
  <img alt="Windows x64" src="https://img.shields.io/badge/Windows-x64-0078D6?logo=windows&logoColor=white" />
  <img alt="Target GT-S5570I" src="https://img.shields.io/badge/Target-GT--S5570I-3DDC84?logo=android&logoColor=white" />
  <a href="https://github.com/Un920/tassve-emulator/releases/tag/v1.1.0"><img alt="Latest Release v1.1.0" src="https://img.shields.io/badge/Release-v1.1.0-29B6F6" /></a>
</p>

## What It Is

TassVE Emulator is a custom Flutter desktop workbench that emulates the hardware profile of the **Samsung Galaxy Mini Plus (GT-S5570I, codename `tassve`)** on top of the legacy QEMU1 Android emulator:

- 240x320 LDPI display with a live VNC display stream
- 270 MB RAM cap monitoring (budget gauge)
- Hardware button pills (Home, Back, Menu, Power, Volume) with keyboard shortcuts
- 1 Hz CPU / RAM / storage telemetry
- Live, filterable Logcat
- ROM slot switcher (multiple isolated AVDs)
- Screenshots and persistent Dark/Light themes with custom accent colors

> [!IMPORTANT]
> **Companion ROM repository: [Un920/tassve-rom](https://github.com/Un920/tassve-rom)**
> Building and testing the modernized GT-S5570I ROM is the entire purpose of this emulator. Without the ROM images and environment from `tassve-rom`, this emulator is not useful on its own.

## Milestone Tracker

| Milestone | Scope | Status |
| --- | --- | --- |
| M1 | Foundation: isolated QEMU1 SDK, headless `tassve` AVD, baseline capture | Complete |
| M2.1 | Material 3 workbench shell, QEMU console control plane, hardware buttons | Complete |
| M2.2 | Live display stream (VNC), touch and swipe input, screenshots | Complete |
| M2.3 | 1 Hz telemetry dashboard, filterable Logcat, checkpoints and tools | Complete |
| M2.4 | Multi-ROM slot system | Complete |
| Workbench Final Polish / v1.0.0 | Stage and dashboard polish, crisp Fit display, persistent themes, portable release | Complete |
| Performance Pass / v1.1.0 | Native RGB565 VNC + LUT, scoped `RepaintBoundary` rendering, `AboveNormal` QEMU1 priority | Complete |

ROM Milestones 3 to 5 (optimization, UI/UX overhaul, real hardware) are tracked in [tassve-rom](https://github.com/Un920/tassve-rom).

## User Guide

### Prerequisites

- Windows 10 or 11, x64
- The companion legacy Android SDK (Emulator 28.0.25 with QEMU1 `emulator-arm.exe`, `platform-tools`) and the AVDs/ROM slots from [tassve-rom](https://github.com/Un920/tassve-rom), stored in a shared `artifacts\` folder (`legacy-sdk\`, `avd\`, `checkpoints\`)
- PowerShell 5.1 (included with Windows)

### Installation

1. Download `tassve-emulator-v1.1.0-win64.zip` from [GitHub Releases](https://github.com/Un920/tassve-emulator/releases).
2. Extract it anywhere that has an `artifacts\` folder in the same folder or in any parent folder:

   ```
   GT-S5570I\
     artifacts\                          legacy-sdk\, avd\, checkpoints\ ...
     tassve-emulator-v1.1.0-win64\
       tassve_workbench.exe
       scripts\                          launch_emu.ps1, stop_emu.ps1, checkpoint_avd.ps1
       data\, *.dll
   ```
3. Run `tassve_workbench.exe`.

### Usage

- **Slots:** pick a ROM slot, then start or stop it from the stage controls. Stop a slot before switching.
- **Hardware buttons:** each pill shows its shortcut: `Home` Home, `Esc` Back, `M` Menu, `P` Power, `Up` / `+` Volume Up, `Down` / `-` Volume Down.
- **Display:** click and drag on the screen for touch input. Use **Fit** for a crisp nearest-neighbor scale of the 240x320 display.
- **Dashboard:** the RAM gauge tracks usage against the 270 MB budget. CPU and storage update at 1 Hz.
- **Logcat:** stream live output and filter by level or text.
- **Screenshots:** the camera button saves a PNG to `artifacts\screenshots\`.
- **Themes:** choose Dark or Light and save custom accent colors as hex swatches. Settings persist in `artifacts\workbench_settings.json`.

### Building from Source

Requires the [Flutter SDK](https://docs.flutter.dev/get-started/install/windows/desktop) (stable, with Visual Studio "Desktop development with C++").

```powershell
git clone https://github.com/Un920/tassve-emulator.git
cd tassve-emulator\emulator-ui
flutter pub get
flutter test
flutter run -d windows
flutter build windows --release
```

The built app is in `emulator-ui\build\windows\x64\runner\Release\`. From a repo checkout the app finds `scripts\` in the repo root and `artifacts\` in the nearest parent folder.

---

<sub>TassVE Emulator is an independent project built with Flutter. It is not affiliated with or endorsed by Google LLC. Flutter and the Flutter logo are trademarks of Google LLC.</sub>

## Changelog

### v1.1.0 - Frame Pipeline & Launch Tuning
- Negotiate native 16-bit RGB565 over VNC (`-55%` TCP bytes/frame vs RGBX32) and unpack with a shared 65,536-entry `Uint32List` LUT (`3.0x` faster AOT, `3.6x` faster JIT)
- Upgrade `RGBX32` and `CopyRect` blitters to `Uint32List` word operations and add an explicit in-flight `FramebufferUpdateRequest` guard
- Isolate the live `CustomPaint` and blurred backlight glow into separate `RepaintBoundary` layers driven by scoped `ValueListenable`s (zero rebuilds of `PhoneStage`, toolbar, `DashboardTab`, or `Active Session` card per frame)
- Raise `emulator-arm.exe` priority to `AboveNormal` in `scripts/launch_emu.ps1` (keeping `-gpu off`, `-no-audio`, `-no-boot-anim`)
- Measured live `tassve_kk_mod` ceiling: peak continuous-drag `28.44` VNC fps / `27.94` SurfaceFlinger fps (`p50 = 33.9 ms`, `p95 = 66.9 ms`, `100%` ARM TCG core). `-gpu host` / `swiftshader_indirect` leave VNC 100% black (`0/153600` bytes); `-gpu angle_indirect` fails GLES init; `-tb-size 64` reduces FPS; direct `/dev/graphics/fb0` over `adb shell` caps at `5.3` fps.

### v1.0.0 - Workbench Final Polish
- Polished phone stage, dashboard cards, crisp Fit display, and persistent themes
- Stacked CPU/RAM info pills
- Portable release: scripts and `artifacts\` found next to the `.exe` or in any parent folder
- Split ROM work into [tassve-rom](https://github.com/Un920/tassve-rom)

### M2.4 - Multi-ROM Slots
- Slot system with isolated AVDs and an Android 4.4 KitKat baseline slot

### M2.3 - Telemetry, Logcat, Checkpoints
- Live 1 Hz CPU/RAM/storage telemetry, filterable Logcat, checkpoints and tools
- Sharp nearest-neighbor display scaling

### M2.2 - Display Stream and Input
- Live screen stream, touch and swipe input, instant screenshots
- High-FPS headless QEMU1 VNC transport replaced ADB framebuffer polling

### M2.1 - Workbench Shell
- Material 3 Flutter shell, QEMU console control plane, 2x2 dashboard grid, accent themes

### M1 - Foundation
- Repo scaffolding, isolated API 15 QEMU1 emulator, headless `tassve` AVD, baseline telemetry capture