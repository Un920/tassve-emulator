# Handoff Guide — TassVE Modern

Cold-start brief for a new AI agent. Read this file first, then [PROJECT_STATUS.md](PROJECT_STATUS.md).

## 1. Exact Windows Workspace Paths and Safety Rules

- **Active Git repo:** `C:\Users\Un9\Desktop\GT-S5570I\tassve-workbench`
- **Git remote:** `https://github.com/Un920/tassve-workbench.git` (branch `main`)
- **Planned external artifact staging (outside Git):** `C:\Users\Un9\Desktop\GT-S5570I\artifacts` (or alternate drive if user approves — see disk warning below)
- **STRICTLY OFF-LIMITS:** `C:\Users\Un9\Desktop\GT-S5570I\backups\`
  - Holds irreplaceable stock NAND/EFS dumps (`bml15.img`) and Nandroid backups.
  - **NEVER** read, list, modify, move, delete, or copy anything from `..\backups\`.
- **Hard target constraints:** Broadcom BCM21553 ARMv6 + VFP @ 832 MHz (**NO ARMv7, NO NEON**), `270 MB` usable RAM cap, `240x320` @ `120 dpi` (LDPI), ~`180 MB` `/data`, Android 4.0.4 / API 15.
- **Route A disk budget:** Strictly `< 2.5 GB` total project usage. Do not download the CM9/AOSP source tree.

## 2. Host Environment Audit (Read-Only, 2026-12-26)

- **OS:** Windows 10 (`10.0.19045`)
- **Workspace drive (`C:\`):** **12.09 GB free** after M1.3 setup and `m1_clean` checkpoint (total `..\artifacts\` usage is **1,599.37 MB / 1.562 GB**, under the `2.5 GB` budget).
- **Other host drives:**
  - `F:\` — `909.64 GB` free / `931.51 GB` total
  - `I:\` — `27.93 GB` free / `28.9 GB` total
- **Installed tools:**
  - `git`: `git version 2.50.0.windows.1` — `C:\Program Files\Git\cmd\git.exe` (`origin` reachable, branch `main`)
  - `adb` (on `PATH`): `Android Debug Bridge version 1.0.41` / `33.0.3-8952118` — `C:\Program Files (x86)\ADB and Fastboot++\adb.exe`
  - `adb` (inside host Android SDK): `1.0.41` / `36.0.2-14143358` — `C:\Users\Un9\AppData\Local\Android\Sdk\platform-tools\adb.exe`
  - `java` / `javac`: OpenJDK `26.0.1` (`build 26.0.1+8-34`) — `C:\jdk-26.0.1\bin\java.exe` (`JAVA_HOME=C:\jdk-26.0.1`). **Watchout:** legacy Android SDK / API 15 Java tools may hit compatibility issues on JDK 26; verify before invoking them.
  - `python`: `Python 3.13.5` — `C:\Python313\python.exe` (launcher `C:\Windows\py.exe`)
  - `flutter`: `3.50.3` (stable, Dart `3.14.3`) — `C:\develop\flutter\bin\flutter.bat`
  - `docker`: `Docker version 29.10.1, build c48360f` — `C:\Program Files\Docker\Docker\resources\bin\docker.exe`
- **Android SDK status:**
  - `ANDROID_HOME`: unset
  - `ANDROID_SDK_ROOT`: unset
  - Existing SDK at `C:\Users\Un9\AppData\Local\Android\Sdk`:
    - `emulator`: `36.3.10` (**QEMU2 only — CANNOT boot API 15 goldfish images**)
    - `platform-tools`: `36.0.2`
    - `build-tools`: `36.1.0`
    - `platforms`: `android-30`, `android-31`, `android-32`, `android-34`, `android-34-ext8`, `android-34-ext10`, `android-34-ext11`, `android-34-ext12`, `android-36`
    - Missing: `android-15`, `system-images`, `cmdline-tools`, `tools`
  - **Do NOT modify `C:\Users\Un9\AppData\Local\Android\Sdk` in place.** Keep M1.2 Emulator `28.0.25` isolated.

## 3. Completed in M1.1

- Created directory structure: `scripts/`, `docs/`, `tools/` (with `.gitkeep`), `emulator-ui/`, `patches/`.
- Created strict `.gitignore` ignoring images, archives, APKs/JARs, native libs, `backups/`, `artifacts/`, `tools/*` (except `.gitkeep` and scripts), SDK/AVD caches, logs, and local indexes (`.codegraph/`, `.projectmem/`).
- Created `README.md`, `PROJECT_STATUS.md`, `HANDOFF.md`, `emulator-ui/README.md`, and `patches/README.md`.
- Completed read-only host environment audit and verified `origin` remote connectivity.
- Committed and pushed initial scaffolding to `origin main` as `chore(m1.1): initialize tassve-workbench scaffolding and handoff docs`.

## 4. Completed in M1.2

- Assembled isolated legacy SDK at `..\artifacts\legacy-sdk\` (without modifying `C:\Users\Un9\AppData\Local\Android\Sdk`):
  - `emulator\` from official `emulator-windows-5395263.zip` (Emulator `28.0.25`, QEMU1 `emulator-arm.exe`, `mksdcard.exe`).
  - `system-images\android-15\default\armeabi-v7a\` from official `https://dl.google.com/android/repository/sys-img/android/sysimg_armv7a-15_r02.zip` (`system.img` = `165.22 MB`; top-level `repository/sysimg_armv7a-15_r02.zip` URL returned HTTP 404).
  - `platforms\android-15\` from official `android-15_r05.zip` (archive extracted as `android-4.0.4`, renamed to `android-15`).
  - `platform-tools\` copied from `C:\Program Files (x86)\ADB and Fastboot++\` (`adb.exe`, `AdbWinApi.dll`, `AdbWinUsbApi.dll`, ADB `33.0.3-8952118`).
  - Deleted the 3 downloaded Google ZIPs after extraction (4 pre-existing user files in `..\artifacts\downloads\` untouched).
- Created constrained AVD `tassve_ics_base` in `..\artifacts\avd\` (UTF-8 without BOM):
  - `hw.cpu.arch=arm`, `hw.cpu.ncore=1`, `hw.ramSize=270`, `vm.heapSize=48`, `240x320` @ `120 dpi`, `hw.mainKeys=yes`, `hw.dPad=yes`, `hw.keyboard=yes`, `disk.dataPartition.size=180M`, `512M` FAT32 `sdcard.img`.
- Added lifecycle scripts (process-local env vars only; never modify global Windows env):
  - Launch (headless): `.\scripts\launch_emu.ps1` (supports `-Gui`, `-WipeData`, `-Port 5554`). Logs to `..\artifacts\emu_boot.log`.
  - Stop: `.\scripts\stop_emu.ps1` (supports `-Port 5554`, `-TimeoutSeconds 20`). Kills only isolated processes under `..\artifacts\legacy-sdk\emulator\` on fallback and disconnects `127.0.0.1:5555`.
- **Verified working QEMU1 flags:** `-avd tassve_ics_base -engine classic -port 5554 -memory 270 -gpu off -no-audio -no-boot-anim -sdcard <avd>\sdcard.img -no-window`
- **Observed quirks / fixes:**
  - `cmd.exe /c` inside `launch_emu.ps1` requires outer wrapping quotes around the full command + redirection string (`""...""`).
  - Emulator `28.0.25` enforces a `340 MB` minimum RAM floor in `hardware-qemu.ini` even with `hw.ramSize=270` and `-memory 270` (`MemTotal: 341560 kB`).
  - ADB `33.0.3` did not auto-register `emulator-5554` (while USB device `0123456789ABCDEF` was attached); `adb connect 127.0.0.1:5555` attaches cleanly. Booted to `sys.boot_completed=1` (`Launcher2`) in `42s`, `uid=0(root)`, SDK `15`, `240x320`.
  - `goldfish_fb_pan_display: timeout wating for base update` appears in kernel log under `-gpu off -no-window`, without blocking boot.
  - `mmcblk0` (`512 MiB`) is detected by kernel, but `df` did not show `/mnt/sdcard` mounted automatically on this headless `r02` boot.
  - Host `adb` calls inside scripts with `$ErrorActionPreference = 'Stop'` fail on stderr messages like `device not found`; use `Continue` when polling ADB.

## 5. Scripts Inventory & Completed in M1.3

### Available Scripts (`scripts/`)
- `scripts/launch_emu.ps1` (`[-Gui] [-WipeData] [-Port 5554]`) — starts isolated QEMU1 emulator with process-local env vars, cleans stale `.lock` files when stopped, starts isolated ADB server, logs boot timestamp to `..\artifacts\emu_launch_time.txt` and stdout/stderr to `..\artifacts\emu_boot.log`.
- `scripts/stop_emu.ps1` (`[-Port 5554] [-TimeoutSeconds 20]`) — stops gracefully via `adb -s emulator-<port> emu kill` or authenticated TCP console `kill` on port `5554`, falls back to terminating only isolated `legacy-sdk\emulator\` processes, and disconnects `127.0.0.1:<port+1>`.
- `scripts/capture_baseline.ps1` (`[-Port 5554] [-BootTimeoutSeconds 240] [-SettleSeconds 10] [-OutDir <path>]`) — resolves serial once (`emulator-<port>` or `127.0.0.1:<port+1>`), captures cold boot time, `/proc/meminfo`, `dumpsys meminfo`, `/proc/stat`, `top`, `ps`, `df`, `mount`, `dumpsys window`, and pulls+validates `240x320` PNG screenshot via `/sdcard/` (never `exec-out`).
- `scripts/checkpoint_avd.ps1` (`-Action save|restore|list [-Name m1_clean] [-Force]`) — offline SHA256-verified backup/restore of `userdata-qemu.img` and `cache.img` under `..\artifacts\checkpoints\<Name>\` (refuses to run while emulator is active).

### Key M1.3 Results (full report: [docs/baseline_m1.md](docs/baseline_m1.md))
- **Baseline:** Cold boot `39.2 s`, `MemTotal 341,560 kB` (Emulator `28.0.25` `340 MB` floor — treat extra `70 MB` as reserved GPU headroom vs real `270 MB` GT-S5570I), `MemFree 146,240 kB`, `Cached 87,308 kB`, `Total PSS 129,410 kB`, `dalvik.vm.heapsize=64m`, idle CPU `9%` (`top`), `/system 161M/775M`, `/data 6M/174M`, `/cache 1M/64M`, `/mnt/sdcard 24K/509M` (auto-mounted by `vold` after settle).
- **Screenshot:** `..\artifacts\m1_baseline.png` (`35,029 bytes`, validated `240x320` RGB PNG).
- **M2 Interface Spec:**
  - **ADB serial:** Even with the physical phone unplugged, `emulator-5554` was not auto-listed; always keep `127.0.0.1:<port+1>` fallback and pass `-s <serial>` to every `adb` command.
  - **Framebuffer (`/dev/graphics/fb0`):** `16 bpp` RGB565, `stride=480`, `virtual_size=240,640` (double-buffered; read `pan` y-offset `0` or `320`), `153,600 bytes/frame`, ~`101–111 ms/frame` via `dd`.
  - **Input:** `/dev/input/event0` (`qwerty2`, `ABS_X 0..239`, `ABS_Y 0..319`, `ABS_Z 0..1`). `input keyevent 82` verified (`1,243 ms`). Keycodes: Power `26`, Vol+ `24`, Vol- `25`, Menu `82`, Home `3`, Back `4`.
  - **Console port `5554`:** Requires auth using `%USERPROFILE%\.emulator_console_auth_token` (never log/commit token). `help`, `avd name`, `avd status`, `event types`, `kill` all work cleanly.
  - **Snapshots vs Checkpoints:** Live QEMU1 `avd snapshot` is unsupported (`KO: No available block device supports snapshots`). Saved clean offline checkpoint `m1_clean` (`22.28 MB`) via `scripts/checkpoint_avd.ps1`.

## 6. Completed in M2.1 (Workbench Shell & QEMU1 Control Plane)

- **Flutter Windows app:** `emulator-ui/` (project `tassve_workbench`, Flutter `3.50.3`, pure `material_ui` + Dart stdlib).
  - Run from `emulator-ui/`: `flutter run -d windows`
  - Verify: `flutter analyze` (`No issues found!`), `flutter test` (`11/11` passed), `flutter build windows --debug` (built `build\windows\x64\runner\Debug\tassve_workbench.exe`).
- **Control plane (`emulator-ui/lib/services/`):**
  - `workspace_path_resolver.dart` — locates repo root (`scripts\launch_emu.ps1`, `stop_emu.ps1`, `checkpoint_avd.ps1`) and sibling `..\artifacts\`.
  - `emulator_process_service.dart` — non-blocking Start/Stop/Restart, status states (`Stopped`, `Starting`, `Booting`, `Running`, `Stopping`, `Error`), ADB serial resolution (`emulator-5554` / `127.0.0.1:5555`), health check timer, and graceful shutdown on window close.
  - `qemu_console_client.dart` — persistent async TCP client to `127.0.0.1:5554`, silent in-memory auth via `%USERPROFILE%\.emulator_console_auth_token` (never logged/surfaced), serialized command queue.
- **Verified QEMU1 console hardware keycodes (`event send EV_KEY:<name>:<1|0> EV_SYN:0:0`):**
  - Power: `KEY_POWER` (Linux `116`, API `26`)
  - Volume Up: `KEY_VOLUMEUP` (Linux `115`, API `24`)
  - Volume Down: `KEY_VOLUMEDOWN` (Linux `114`, API `25`)
  - Menu: `KEY_MENU` (Linux `139`, API `82`)
  - Home: `KEY_HOME` (Linux `102`, API `3`)
  - Back: `KEY_BACK` (Linux `158`, API `4`)
  - **Important quirk:** QEMU1 `event codes EV_SYN` has no string aliases — `EV_SYN:SYN_REPORT:0` fails with `KO:`; always use numeric `EV_SYN:0:0`.
- **UI Shell (`emulator-ui/lib/theme/`, `lib/ui/`, `windows/runner/`):**
  - Default Dark mode + `#8E16DE` purple seed with `DynamicSchemeVariant.fidelity`; Theme Changer dialog (Dark/Light toggle, 6 curated swatches, custom 6-digit hex input with live preview).
  - Native Win32 16:9 client-area lock: launches at `1280x720`, enforces `1120x630` minimum (`WM_GETMINMAXINFO`), locks all 8 drag edges/corners (`WM_SIZING`, default Flutter icon kept).
  - Compact `NavigationRail` + always-pinned GT-S5570I phone stage (`2x`/`3x` clamped `3:4` viewport, accent rim, 6 tactile press/release hardware buttons, slim status strip underneath bezel so M2.2 `fb0` stays unobstructed) + desktop keyboard shortcuts (`Esc` Back, `Home` Home, `M` Menu, `P` Power, `↑`/`=`/`+` Vol+, `↓`/`-` Vol−; disabled during `EditableText` focus).
  - `AnimatedSwitcher` workspace: balanced 2×2 `Dashboard` (no vertical scroll at 16:9; custom-painted radial gauges for CPU Load and RAM Budget with `70 MB` marker vs `340 MB` floor, Storage bars, Active Session), `Logcat`, `Checkpoints`, `Tools` (live QEMU `:5554` ping).
- **Disk budget after M2.1:** `..\artifacts\` `1,603.09 MB` (`1.566 GB`), `emulator-ui\build\` `323.89 MB` (gitignored), `C:\` `12.89 GB` free.

## 7. Completed in M2.2 (Live Screen Streaming, Touch/Swipe Input & 1-Click Screenshots)

- **Screen streaming (`emulator-ui/lib/services/screen_stream_service.dart`):**
  - `ScreenStreamSource` abstract interface + `AdbFramebufferClient` pure Dart TCP client (`127.0.0.1:5037`, `host:transport:<serial>` -> `framebuffer:`).
  - Verified `fbinfo` header (`version=1`, `52 bytes`, 13 LE `uint32`s): `bpp=16` (`RGB565`), `size=153600`, `width=240`, `height=320`, `R:11/5`, `G:5/6`, `B:0/5`, `A:0/0`. Streams immediately with no 1-byte ack and closes after each frame.
  - Supports RGB565, 32-bit RGBA8888, BGRA8888 (and generic bitfield fallback) into reusable buffers with exact `bytesEqual` frame deduplication so idle screens skip `ui.decodeImageFromPixels`.
  - Strict `ui.Image.dispose()` hygiene on swap, late decode, stop, and dispose; automatic lifecycle wired to `EmulatorProcessService` (`Running` -> start, non-`Running`/Stop/Exit -> stop); backoff auto-recovery on socket hiccups.
  - Measured performance: Python probe `6.14 fps` (`136.0–207.4 ms`); live Dart client `4.82–5.49 fps` (`decodeMs: 14.49–15.02 ms`).
- **Touch & drag input (`emulator-ui/lib/services/qemu_console_client.dart`, `lib/ui/widgets/phone_stage.dart`):**
  - Added `touchDown(x, y)`, `touchMove(x, y)`, and `touchUp(x, y)` sharing `_serialQueue` with `tcpNoDelay: true`.
  - Verified QEMU1 sequence on `/dev/input/event0` (`qwerty2`):
    - Down: `event send EV_ABS:ABS_X:<x> EV_ABS:ABS_Y:<y> EV_KEY:BTN_TOUCH:1 EV_SYN:0:0`
    - Move: `event send EV_ABS:ABS_X:<x> EV_ABS:ABS_Y:<y> EV_SYN:0:0`
    - Up: `event send EV_ABS:ABS_X:<x> EV_ABS:ABS_Y:<y> EV_KEY:BTN_TOUCH:0 EV_SYN:0:0`
  - `ViewportCoordinateMapper.mapLocalToAndroid` clamps local viewport coords to `0..239 x 0..319`.
  - `_InteractivePhoneViewport` crossfades (`AnimatedSwitcher`) from placeholder into crisp `FilterQuality.none` `CustomPainter`, throttles move events (`>= 25 ms` & `>= 2 px`), draws a subtle accent touch dot/ring, and shows live stream telemetry (`Live • 240×320 • X.X fps`) in the bottom status strip.
- **1-click PNG screenshots (`emulator-ui/lib/services/screenshot_service.dart`):**
  - Encodes active `ui.Image` directly via `toByteData(format: ui.ImageByteFormat.png)` into `..\artifacts\screenshots\tassve_YYYYMMDD_HHMMSS.png` (outside Git, auto-created, non-colliding suffix).
  - Wired to both the `PhoneStage` top bar icon button and the `ToolsTab` stream/screenshot card, with a floating Material 3 `SnackBar` and "Open Folder" Explorer action.
- **Verified gates:** `flutter analyze` (0 issues), `flutter test` (`25/25` passed), `flutter build windows --debug` (succeeded), live E2E (`LIVE_SWIPE_DIFF=68.80%`, `LIVE_KEY_OK=true latencyMs=2`, valid `240x320` PNG `42,170 bytes`, `ORPHAN_EMU=NONE`).

## 8. Completed in M2.2b (High-FPS Headless QEMU1 VNC Transport)

- **Benchmark summary (`emulator-arm.exe` `28.0.25`, `-engine classic`):**
  - **Option A — Headless QEMU1 VNC (`-no-window -qemu -vnc 127.0.0.1:0`, `-gpu off`) [CHOSEN]:** RFB `003.008`, `SecurityType=None`, native `240x320`, `28.79 fps` full-frame pull (`avg 34.58 ms`), `24.24 fps` incremental drag (`avg 22 KB/update`), `0 bytes/s` idle, zero stray windows (`MAIN_WINDOW_HANDLE=0`).
  - **Option B — Off-screen Win32 capture [REJECTED]:** `PrintWindow` `60.26 fps` / `BitBlt` `1424 fps`, but spawned 4+ visible windows (`192x256` DPI-scaled emulator, `ToolControlsWindow`, 2 modal Qt popups).
  - **GPU A/B:** Kept **`-gpu off`** (`swiftshader_indirect` and `host` rendered `0.0%` non-black pixels and timed out on VNC).
- **Implementation:**
  - `scripts/launch_emu.ps1` appends `-qemu -vnc 127.0.0.1:<display>` in headless mode (`display = max(0, (Port - 5554) / 2)`; port `5554` -> `127.0.0.1:5900`).
  - `emulator-ui/lib/services/vnc_screen_stream_client.dart`: pure Dart RFB 3.8 client (`VncScreenStreamClient`, default transport in `EmulatorProcessService`) with `Raw` (`RGBX32` LE + forced alpha `255`, `RGB565` LE, generic fallback), overlap-safe `CopyRect`, `DesktopSize`, pipelined incremental updates, idle FPS decay timer, backoff auto-reconnect, and strict `ui.Image.dispose()` hygiene.
  - `AdbFramebufferClient` remains in `screen_stream_service.dart` as fallback/diagnostic transport; `ScreenStreamSource.transportLabel` drives status strip (`Live (VNC) • 240×320 • XX.X fps`) and `ToolsTab`.
- **Verified gates:** `flutter analyze` (0 issues), `flutter test` (`31/31` passed), `flutter build windows --debug` (succeeded), live active-motion E2E (`VNC_FRAME0=240x320 nonBlack=94.4%`, `VNC_IDLE_CHECK=decodedDelta:0`, `VNC_UNLOCK_DIFF=68.37%`, `VNC_ACTIVE_3S=decoded:78 avgFps:25.85 liveFps:28.51 capMs:0.70 decodeMs:0.88`, valid `240x320` PNG `48,439 bytes`, `MAIN_WINDOW_HANDLE=0`, `ORPHAN_EMU=NONE`).

## 9. Completed in M2.3 (Live 1 Hz Telemetry, Filterable Logcat, Checkpoints UI & Tools — Milestone 2 COMPLETE)

- **Persistent 1 Hz telemetry (`emulator-ui/lib/services/telemetry_service.dart`):**
  - Single persistent `adb -s <serial> shell` loop using pure Bourne `case` syntax, `read -r line < /proc/stat`, `cat /proc/meminfo`, and plain `df` every 5s (avoids per-second `adb` forking and Android 4.0.3 `mksh` `[` quirks).
  - ICS memory math (no `MemAvailable`): `activeUsedMb = max(0, (MemTotal - MemFree - Buffers - Cached) / 1024)`, `cachedMb = (Cached + Buffers) / 1024`, `freeMb = MemFree / 1024`, `reservedGapMb = max(0, totalMb - 270)`.
  - Drives live 2×2 `DashboardTab`: `Live • 1 Hz` pill, CPU radial gauge + 60s `CustomPainter` sparkline, RAM radial gauge with aligned `270 MB` ceiling tick + orange `70 MB` reserve (amber `>= 230 MB`, red `>= 270 MB`), live Storage bars, and real-time Active Session (live VNC FPS + `mm:ss` uptime).
- **Filterable Logcat (`emulator-ui/lib/services/logcat_service.dart`, `lib/ui/tabs/logcat_tab.dart`):**
  - Streams `adb -s <serial> logcat -v threadtime` (no `-T` on API 15), 3,000-line bounded queue, 50 ms coalesced notifications, `V/D/I/W/E` level filter, search box, Pause/Resume, Auto-scroll, Clear View + `logcat -c`, click-to-copy, and export to `..\artifacts\logs\logcat_YYYYMMDD_HHMMSS.txt`.
- **Checkpoints UI (`emulator-ui/lib/services/checkpoint_service.dart`, `lib/ui/tabs/checkpoints_tab.dart`):**
  - Scans `..\artifacts\checkpoints\`, validates `metadata.json` SHA256 manifests, wires Save/Restore/Delete to `scripts\checkpoint_avd.ps1` (clean stop before save/restore, `m1_clean` protected).
- **Tools Tab (`emulator-ui/lib/ui/tabs/workspace_tabs.dart`):**
  - Keeps QEMU Console Ping, Hardware Keys table, and 1-Click Screenshot; adds **Install APK** (native PowerShell OpenFileDialog + `adb -s <serial> install -r`) and **Send Text** (escaped ASCII via `adb -s <serial> shell input text`).
- **Verified gates:** `flutter analyze` (0 issues), `flutter test` (`41/41` passed), `flutter build windows --debug` (succeeded), live E2E (`7` 1 Hz ticks, CPU `2.0% -> 46.6%` on Menu key, 4/4 `df` mounts, `697/697` parsed `threadtime` logcat lines, `m1_clean` `22.28 MB` SHA256 manifest valid, `ORPHAN_EMU=NONE`, `LEAKED_ADB=NONE`).
- **UI Sharpness & Label Polish:** `PhoneStage` supports DPR-aware integer physical-pixel scaling (`1x / 2x / 3x / Fit`, border outside exact viewport pixels) and `Sharp / Smooth` filter toggle (`Sharp` default: `FilterQuality.none` + `isAntiAlias: false`). `DashboardTab` spec chips, breakdown pills (RAM row now `Free / Cache / Active`, removing duplicate `Rsv`), reserve note, and `Active Session` values use `FittedBox(fit: BoxFit.scaleDown)` with zero ellipsis clipping at `1280x720` and `1120x630`.

## 10. Completed in M2.4 (Multi-ROM Slot System & Android 4.4.4 KitKat API 19 Baseline)

- **ROM Slot Registry (`..\artifacts\avd\slots.json`, outside Git, auto-seeded if absent):**
  - `activeSlotId` defaults to `tassve_ics_base`. Seeded with two protected baseline slots:
    - `tassve_ics_base` — ICS 4.0.3 (Baseline), API `15`, `CM9 Beta 5.1 MTD`
    - `tassve_kk_base` — KitKat 4.4.2 (Baseline; `r03` image reports `4.4.4`), API `19`, `CM11 Final MTD`
- **Scripts updated:**
  - `scripts/launch_emu.ps1` (`[-AvdName tassve_ics_base] [-Port 5554] [-Gui] [-WipeData]`) — boots any slot's AVD with its own `sdcard.img` and verified QEMU1 VNC flags (`-engine classic -gpu off -no-window -qemu -vnc 127.0.0.1:<display>`).
  - `scripts/checkpoint_avd.ps1` (`-Action save|restore|list [-AvdName tassve_ics_base] [-Name ...] [-Force]`) — per-slot isolation under `..\artifacts\checkpoints\<avdName>\<checkpointName>\`. Existing `m1_clean` migrated to `..\artifacts\checkpoints\tassve_ics_base\m1_clean\` (SHA256 verified); KitKat baseline saved at `..\artifacts\checkpoints\tassve_kk_base\kk_clean\` (`246.00 MB`).
  - `scripts/capture_baseline.ps1` default `-BootTimeoutSeconds` bumped to `300`.
- **Flutter Workbench (`emulator-ui/`):**
  - `SlotService` (`lib/services/slot_service.dart`): atomic `slots.json` writes, `switchSlot`, `cloneSlot` (copies `.ini` + `.avd\`, rewrites `path`/`path.rel`/`AvdId`/`avd.ini.displayname`/`sdcard.path`, skips `*.lock` and `hardware-qemu.ini`), `deleteSlot` (blocks baseline and active slots), strictly refuses all mutations unless `EmulatorState.stopped`.
  - `CheckpointService` scoped to `..\artifacts\checkpoints\<activeAvdName>\` with `m1_clean` and `kk_clean` protected.
  - Compact ROM Slot chip/dropdown in `PhoneStage` top bar (locked with lock icon + tooltip when running), slot/API badge in `Dashboard` Active Session card, and **Slots & Checkpoints** management tab.
  - `TelemetryParser.parseAndroidDf` updated to accept `/storage/sdcard` as fallback alias for `/mnt/sdcard` on API 19.
- **ICS vs KitKat E2E Summary (full report: [docs/baseline_m2_4_kitkat.md](docs/baseline_m2_4_kitkat.md)):**
  - **ICS (`tassve_ics_base`):** cold boot `39.2 s`, active RAM `105.5 MB`, cached `85.3 MB`, free `142.8 MB`, `/system` `161M/775M`, `/data` `6M/174M`, VNC `28.79 fps` pull / `24.24–28.51 fps` active.
  - **KitKat (`tassve_kk_base`):** cold boot `69.8 s`, `ro.config.low_ram=true`, active RAM `70.7 MB`, cached `109.2 MB`, free `151.2 MB`, `/system` `261.9M/541.9M`, `/data` `13.4M/177.0M`, VNC `28.41 fps` pull / `32.31 fps` active (`KK_SWIPE_DIFF=89.98%`), `KEY_MENU` `0.15 ms`, screenshot `..\artifacts\screenshots\tassve_kk_20261227_043323.png` (`18,645 bytes`).
  - **Disk usage:** `..\artifacts\` = **`3,500.81 MB (3.419 GB)`** (`9.96 GB` free on `C:\`; `downloads_m24\` deleted).
  - **Verified gates:** `flutter analyze` (`No issues found!`), `flutter test` (`49/49` passed), `flutter build windows --debug` (succeeded), `ORPHAN_EMU=NONE`.

## 11. Completed in M3.1 (Deep KitKat Audit & Blueprint)

- Script: `scripts/audit_kitkat.ps1` (read-only; raw dumps to `..\artifacts\audits\m3_1_raw\`, outside Git). Report: [docs/m3_audit_kitkat.md](docs/m3_audit_kitkat.md).
- **Gotcha:** an emulator started by `launch_emu.ps1` died when the launching shell session ended. Launch and run the audit in one PowerShell command line. KitKat registers as `emulator-5554`; do not also `adb connect 127.0.0.1:5555`.
- **ODEX status: hybrid.** `92` `.odex` files (framework 34, priv-app 22, app 36) and `classes.dex` still inside every probed jar/apk. No deodex step; baksmali the in-archive dex, delete the sibling `.odex` after patching, and remove dependent `.odex` files when patching boot-classpath jars.
- **`system.img`:** `576,716,800 B` (550 MiB), raw non-sparse ext4 (`0xEF53`, 4096 B blocks).
- **Top RAM:** `system` 16,928 kB, `zygote` 16,637, `com.android.systemui` 15,842, `com.android.launcher` 11,012, `com.android.phone` 7,745 (PSS). Used RAM `105,438 kB`. Idle extras: `MediaPlaybackService`, `printspooler`.
- **Keylayout:** `qwerty2` (`/dev/input/event0`) loads `/system/usr/keylayout/qwerty.kl`. `key 139 MENU WAKE_DROPPED` is the Left-key remap target (`APP_SWITCH`). `Generic.kl` has the same line for virtual devices.
- **Telephony:** `settings get global preferred_network_mode` = `0`; no `ro.telephony.*` or `telephony.lteOn*` props; APKs are `/system/priv-app/TeleService.apk` and `Settings.apk` (no `Phone.apk`).
- **Other:** `156` CA certs; `ro.kernel.android.checkjni=1`; no zram/swap in goldfish kernel `3.4.0`; no CM11 ZIP in `..\artifacts\downloads\`.

## 12. Completed in M3.2 (Isolated Mod Slot, Benchmark Harness & Bytecode Toolchain)

- **Launcher detachment & ADB serial fixes:**
  - `run_command` shells run inside a Windows Job Object (`LimitFlags=0x2000`, `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`), which killed `Start-Process` children on shell exit. `scripts/launch_emu.ps1` now spawns via CIM `Win32_Process.Create` (`ShowWindow=0`) using transient `..\artifacts\emu_launch_cmd.cmd`.
  - Both `tassve_ics_base` and `tassve_kk_base` auto-register as `emulator-5554` (ICS sits `offline` ~16s while TCP `5555` is open). Unified single-serial rule across `launch_emu.ps1`, `stop_emu.ps1`, `audit_kitkat.ps1`, `capture_baseline.ps1`, and `EmulatorProcessService.resolveAdbSerialDecision` (never `adb connect 127.0.0.1:<port+1>` while `emulator-<port>` is listed in any state; disconnect duplicate TCP when online).
  - `scripts/audit_kitkat.ps1` verified clean end-to-end (`SERIAL=emulator-5554`, `SDK=19`, all 7 dumps non-empty).
- **Isolated writable slot (`tassve_kk_mod`):**
  - Registered in `..\artifacts\avd\slots.json` (`isBaseline: false`).
  - **Writable persistence rule (empirically proven on QEMU1 `28.0.25`):** place the slot's private copy at `..\artifacts\avd\tassve_kk_mod.avd\system-qemu.img` AND pass `-writable-system` (`launch_emu.ps1` does this automatically **only** when `system-qemu.img` exists in the AVD dir, keeping baselines read-only).
  - **Fast rollback:** `Copy-Item ..\artifacts\legacy-sdk\system-images\android-19\default\armeabi-v7a\system.img ..\artifacts\avd\tassve_kk_mod.avd\system-qemu.img -Force` + `.\scripts\checkpoint_avd.ps1 -Action restore -AvdName tassve_kk_mod -Name mod_clean` (manifest in `..\artifacts\checkpoints\tassve_kk_mod\mod_clean\system_stock_manifest.json`).
  - Stock `legacy-sdk` API 19 `system.img` SHA256 verified unchanged: `792C3D008F8BDD94718516FC283394BF856F436B6DFBD7174B49D71CFCDE5158`.
- **Benchmark harness & TLS probe:**
  - Run: `.\scripts\bench_rom.ps1 -AvdName tassve_kk_mod -Label <name>` -> saves JSON + Markdown to `..\artifacts\benchmarks\<name>_<timestamp>.{json,md}` (cold boot, idle ActiveUsed/TotalPSS + 270 MB headroom, Top 15 PSS, Keyguard-unlocked `Settings`/`Dialer`/`Calculator`/`Launcher` `am start -W`, post-stress RAM/LMK, crash/loop scan, config probes, `cacerts` count, live `dalvikvm` `TlsProbe`).
  - Unmodified baseline (`m3_2_kk_unmodified_20261227_060007`): boot `52.2 s`, idle ActiveUsed `77.25 MB` (`192.75 MB` headroom), idle Total PSS `107.64 MB` (`162.36 MB` headroom), launches `Settings 2234 ms / Dialer 1903 ms / Calculator 1546 ms / Launcher 0 ms`, post-stress ActiveUsed `93.66 MB` / Total PSS `124.69 MB` / LMK `0`, `fatal=0 anr=0 native=0 strict=4 systemui=0 loops=9`, `cacerts=156`, `enabled=[SSLv3, TLSv1]`, `supported=[SSLv3, TLSv1, TLSv1.1, TLSv1.2]`, `tls12EnabledByDefault=false`.
- **Verified bytecode toolchain (`..\artifacts\tools\`, OpenJDK `26.0.1`):**
  - Check / rebuild probe: `.\scripts\tools_check.ps1 [-RebuildProbe]`
  - `baksmali` / `smali` (`3.0.10`): `java -jar ..\artifacts\tools\baksmali-3.0.10-fat.jar d --api 19 -o <dir> <jar|apk>` and `java -jar ..\artifacts\tools\smali-3.0.10-fat.jar a --api 19 -o <dex> <dir>`. (Note: KitKat `conscrypt.jar` package path is `com/android/org/conscrypt/`.)
  - `apktool` (`2.12.1`, default `aapt2`): `java -jar ..\artifacts\tools\apktool_2.12.1.jar if framework-res.apk -p <fwDir>`, `d -f -p <fwDir> -o <decDir> <apk>`, `b -p <fwDir> -o <outApk> <decDir>`. (`apktool 3.0.3` was removed after failing to link API 19 `framework-res.apk` attributes.)
- **Disk usage after M3.2:** `..\artifacts\` = **`5,089.45 MB (4.970 GB)`**, `C:\` free = **`8.38 GB`**.
- **Flutter gates:** `flutter analyze` (0 issues), `flutter test` (`54/54` passed), `flutter build windows --debug` (succeeded).

## 13. Completed in M3.3 (Tier 1 Optimizations, Key 139 Recents Remap & Modern CA Roots)

- **Patch suite (`scripts/patches/m3_3/`, idempotent, PowerShell 5.1, safety-gated to refuse baselines):**
  - `_common.ps1` (shared guards, single-serial boot wait, `/system` rw/ro, LF writes, authenticated QEMU console helper)
  - `apply_m3_3.ps1` (orchestrator supporting `-Modules @('A','B','C','D','E')` and `-NoReboot`)
  - `01_dalvik_buildprop.ps1`, `02_debloat.ps1`, `03_kernel_vm_lmk_io.ps1`, `04_keylayout_recents.ps1`, `05_modern_cacerts.ps1`, `CaProbe.smali`
- **Verified results (full report: [docs/m3_3_tier1_results.md](docs/m3_3_tier1_results.md)):**
  - **CheckJNI & Dalvik (Module A):** `dalvik.vm.checkjni=false` turns runtime CheckJNI **`OFF`** even though QEMU cmdline forces `ro.kernel.android.checkjni=1`. Added `ro.config.low_ram=true`, 270 MB Dalvik heap props (`5m/32m/64m/0.75/512k/2m`), conservative `ro.hwui.*` caches, `persist.sys.strictmode.disable=true` (`StrictMode` `4 -> 0`), and `0.5x` animation scales.
  - **Debloat (Module B):** removed **47** safe bloat files (**`24.45 MB`**, `/system` `261.9M -> 237.5M`), disabled `com.android.music`. Non-fatal `RemotePrintSpooler` `TimeoutException` queued for M3.5.
  - **Verified boot hook (Module C):** SELinux is `Enforcing`; no `init.d` or `install-recovery.sh`. Wired `/system/etc/tassve_tune.sh` (`0755 root:root`) into `/system/etc/init.goldfish.sh` (`0550 root:shell`, `goldfish-setup` oneshot) with a detached `sys.boot_completed=1` re-apply (`sys.tassve.tuned=1`). Verified live: `minfree=2048,3072,4096,5120,6144,8192`, `vfs_cache_pressure=50`, `swappiness=0`, `dirty=10/3`, `min_free_kbytes=2048`, `mtdblock0/1/2` + `mmcblk0` = `[noop]`.
  - **Key 139 Recents (Module D):** `qwerty.kl` + `Generic.kl` `key 139 MENU -> APP_SWITCH`. Verified `input keyevent 82` still unlocks Keyguard, physical Left bezel opens `com.android.systemui/.recent.RecentsActivity` (`..\artifacts\screenshots\m3_3_recents.png`), long-press Home clean.
  - **Modern CA roots (Module E):** added **18** non-expired roots (`156 -> 174`, collision-safe SHA-256 check, staged under `..\artifacts\tools\cacerts\`). `CaProbe` confirmed `ACCEPTED_ISSUERS=174`, `18/18` matched, zero SSL/KeyStore errors.
  - **Benchmark (`m3_3_kk_tier1_20261227_063411` vs `m3_2_kk_unmodified_20261227_060007`):** boot `52.2 -> 49.8 s`, idle ActiveUsed `77.25 -> 74.34 MB` (`195.66 MB` headroom), idle Total PSS `107.64 -> 105.39 MB`, Dialer `1903 -> 1500 ms`, Calculator `1546 -> 1202 ms`, post-stress ActiveUsed `93.66 -> 91.07 MB` / Total PSS `124.69 -> 120.81 MB`, `fatal=0 anr=0 native=0 strict=0 systemui=0 loops=9`, `cacerts=174`.
  - **Integrity & disk:** `ORPHAN_EMU=NONE`, stock `system.img` SHA256 unchanged (`792C3D008F8BDD94718516FC283394BF856F436B6DFBD7174B49D71CFCDE5158`), checkpoint `m3_3_tier1` saved (`246 MB` + `system_m3_3_manifest.json`, `system-qemu.img` SHA256 `2B1F011A65C881F8A4076E8B544521D685AE7AD25B4EA72E300986BD88A6B370`). `..\artifacts\` = **`5,335.57 MB (5.211 GB)`**, `C:\` free = **`8.13 GB`**.

## 14. Completed in M3.4a (Boot-Classpath Engine: `conscrypt.jar` + `services.jar`)

- **Patch suite (`scripts/patches/m3_4/`, context-verified, idempotent, PowerShell 5.1, safety-gated to refuse baselines):**
  - `_common.ps1`, `00_backup_m3_4a.ps1`, `rollback_m3_4a.ps1`, `01_conscrypt_tls12.ps1`, `02_services_engine.ps1`, `apply_m3_4a.ps1`, `TlsLiveProbe.smali`, `TrustAllTm.smali`.
- **Fast rollback (`..\artifacts\backups_m3_4a\`, `37.25 MB`, no duplicated `system-qemu.img`):**
  - Holds pre-M3.4a `conscrypt.jar`, `services.jar`, and 73 dependent `.odex` files + `manifest.json` (`core.odex` and `core-libart.odex` kept untouched on guest). Replay rollback via `.\scripts\patches\m3_4\rollback_m3_4a.ps1 -Target All|Conscrypt|Services`.
- **Verified results (full report: [docs/m3_4a_core_engine.md](docs/m3_4a_core_engine.md)):**
  - **ODEX invalidation:** 75/75 `.odex`-paired archives contain `classes.dex`; removing 73 dependent `.odex` freed `35.9 MB` on `/system` (`237.5M -> 201.6M`); `/data` rose to `45.3M / 177.0M` (`131.7M` free).
  - **TLS 1.2 + AEAD GCM (`conscrypt.jar`):** exposed 14 native OpenSSL `1.0.1e` GCM/SHA-256/SHA-384 suites, set `getDefaultProtocols()` to `["TLSv1", "TLSv1.1", "TLSv1.2"]` (kept `SSLv3` supported for OkHttp fallback), reordered 27 default ciphers, added `CipherSuite.getByName()` null-guards in `OpenSSLServerSocketImpl` and `OpenSSLSocketImpl`. Live probes passed: `TlsProbe` `tls12EnabledByDefault=True`, `https://example.com` `HTTP_CODE=200` `TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256`, `www.google.com:443` `TLSv1.2` `TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256`, local Python TLS 1.2-only server `10.0.2.2` `TLSv1.2` `ECDHE-RSA-AES128-GCM-SHA256`.
  - **Memory & boot engine (`services.jar`):** `ProcessList` + inlined `AMS` tuned to 270 MB (`mOomMinFreeLow=[8,12,16,20,24,32] MB`, `baseline=350 MB` -> `oom 32768 kB, restore limit 10922 kB`, `MAX_CACHED_APPS=6`, `MAX_EMPTY_TIME=5m`, `TRIM_CRITICAL=1`, `TRIM_LOW=2`); `AssetAtlasService` skipped on `low_ram` (`-2.25 MB` GraphicBuffer leak); `PrintManagerService` + `RemotePrintSpooler` guarded against missing `PrintSpooler.apk` (0 hits, 10s boot stall gone). Live 6-app pressure test verified `empty #5` / `cached #3` kills, `mLastMemoryLevel=0`, `STRESS_CRASHES=0`.
  - **Benchmark (`m3_4a_core_engine_20261227_073029` vs `m3_3_kk_tier1` vs `m3_2_kk_unmodified`):** boot `52.2 -> 49.8 -> 47.6 s`, idle ActiveUsed `77.25 -> 74.34 -> 72.22 MB` (`197.78 MB` headroom), idle Total PSS `107.64 -> 105.39 -> 102.56 MB`, post-stress ActiveUsed `93.66 -> 91.07 -> 80.22 MB` (`-13.44 MB`), post-stress Total PSS `124.69 -> 120.81 -> 109.06 MB` (`-15.63 MB`), `fatal=0 anr=0 native=0 strict=0 systemui=0 loops=9`, `cacerts=174`, `tls12EnabledByDefault=True`.
  - **Integrity & disk:** `ORPHAN_EMU=NONE`, stock `system.img` SHA256 unchanged (`792C3D008F8BDD94718516FC283394BF856F436B6DFBD7174B49D71CFCDE5158`), post-M3.4a manifest `..\artifacts\backups_m3_4a\m3_4a_post_manifest.json` (`system-qemu.img` `3231AEF80DCEABBC4EA5C8781600805B42E115F192D9D88308777251A0389500`). `..\artifacts\` = **`5,372.85 MB (5.247 GB)`**, `C:\` free = **`7.75 GB`**.

## 15. Completed in M3.4b (UI Layer & Essential System Apps — Milestone 3.4 COMPLETE)

- **Patch suite (`scripts/patches/m3_4/`, context-verified, idempotent, PowerShell 5.1, safety-gated):**
  - `_common_m3_4b.ps1`, `00_backup_m3_4b.ps1`, `rollback_m3_4b.ps1`, `03_systemui_opt.ps1`, `04_launcher_opt.ps1`, `05_telephony_settings_opt.ps1`, `06_essential_ui_apps_opt.ps1`, `apply_m3_4b.ps1`.
- **Fast rollback (`..\artifacts\backups_m3_4b\`, `64.33 MB`, 10 pre-M3.4b APKs/JARs + SHA-256 `manifest.json`):**
  - Replay rollback via `.\scripts\patches\m3_4\rollback_m3_4b.ps1 -Target All|FrameworkRes|Framework|SystemUI|Keyguard|Launcher|TeleService|Settings|Essential`.
- **Key results (full report: [docs/m3_4b_ui_apps.md](docs/m3_4b_ui_apps.md)):**
  - **Signing:** KitKat `PackageManagerService` accepts original `META-INF` + `AndroidManifest.xml` with `ZIP_STORED` 4-byte-aligned `resources.arsc` (`sigerr=0`, `fatal=0`). `framework-res.apk` patched directly in binary `resources.arsc` (bypassing `aapt2` API 19 `styles.xml:2901` compile error).
  - **`SystemUI.apk`:** `ImageWallpaper` `960x800` `RGBX_8888` -> `240x320` `RGB_565` (20x smaller, center-crop offset fix), `DATA_4G`/`DATA_LTE` -> `DATA_3G`, Recents max tasks `21 -> 8`, dimens `164x145dp -> 120x100dp`. Idle Ashmem `2,430 -> 106 kB (-95.6%)`, PSS `15,895 -> 13,032 kB` (`12,084 kB` final).
  - **`Launcher2.apk`:** `1x` wallpaper request, native `120 dpi` `IconCache`, disabled offscreen `LAYER_TYPE_HARDWARE` (`9,622 -> 8,787 kB` idle / `8,568 kB` post-drawer / `7,790 kB` final).
  - **`TeleService.apk` + `Settings.apk` + `build.prop`:** all 4G/LTE/CDMA/EvDo/Global options stripped (`3G=0`, `2G=1` verified), `ro.telephony.default_network=0`, `telephony.lteOnGsmDevice=0`, `telephony.lteOnCdmaDevice=0`, dead `Printing` header removed (`Printing visible: False`).
  - **`framework-res.apk`:** `thumbnail_height`/`thumbnail_width` `164x145dp -> 120x100dp` (~49% smaller bitmaps).
  - **4-way benchmark (`m3_4b_ui_apps_20261227_083330`):** idle ActiveUsed `77.25 -> 74.34 -> 72.22 -> 70.90 MB` (`199.10 MB` headroom), idle Total PSS `107.64 -> 105.39 -> 102.56 -> 99.13 MB` (`170.87 MB` headroom), post-stress ActiveUsed `93.66 -> 91.07 -> 80.22 -> 75.94 MB` (`-18.9%`), post-stress Total PSS `124.69 -> 120.81 -> 109.06 -> 102.48 MB` (`-17.8%`), `fatal=0 anr=0 native=0 strict=0 systemui=0`, `cacerts=174`, `tls12EnabledByDefault=True`.
  - **Integrity & disk:** `ORPHAN_EMU=NONE`, stock `system.img` SHA-256 unchanged (`792C3D008F8BDD94718516FC283394BF856F436B6DFBD7174B49D71CFCDE5158`), `..\artifacts\work\` cleaned, `..\artifacts\` = **`5,437.51 MB (5.310 GB)`**, `C:\` free = **`7.62 GB`**.

## 16. Completed in M3.5 (Bug Elimination, Hardware/Settings Purge, Locale Pruning & Final Soak — ALL OF MILESTONE 3 COMPLETE)

- **Patch suite (`scripts/patches/m3_5/`, deterministic, reversible, PowerShell 5.1, safety-gated):**
  - `_common_m3_5.ps1`, `rollback_m3_5.ps1`, `patch_arsc_values.py`, `prune_arsc_locales.py`, `01_deep_debloat_livewp.ps1` .. `08_logcat_cleanup.ps1`, `apply_m3_5.ps1`.
  - Top-level full M3 replay runner: `scripts/patches/apply_m3_all.ps1` (`M3.3 -> M3.4a -> M3.4b -> M3.5`).
- **Fast rollback (`..\artifacts\backups_m3_5\`, `57.26 MB`, no duplicated `system-qemu.img`):**
  - Restores pre-M3.5 files via `.\scripts\patches\m3_5\rollback_m3_5.ps1 -Target All`.
- **Headline results (full report: [docs/m3_5_bugfix_soak_results.md](docs/m3_5_bugfix_soak_results.md)):**
  - **Module A:** removed 7 `/data/app` SDK/debug/live-wallpaper APKs (`-6.25 MB` on `/data`), `android.software.live_wallpaper.xml`, and empty `/system/tts`.
  - **Module B:** removed `/system/app/Fallback.apk` (root cause of `"Unsupported action"` in `DocumentsUI` `ACTION_GET_CONTENT image/*`).
  - **Module C:** fixed `Launcher2` widget clipping past dock (`workspace_cell_height_port` `100->70dp`, `bottom_padding` `62->70dp`, `clipChildren/clipToPadding=true`; clean-repacked `15.43 MB`, `381` entries). `Analog clock` bottom bound `313 -> 264 px`.
  - **Module D:** unbound long-press Home (`config_longPressOnHomeBehavior` `0x010e0028` `1->0` in `framework-res.apk`); Left Key 139 still opens Recents.
  - **Module E:** disabled Daydream (`0x01110048/49=0`), trimmed `jazzhand`/`camera.autofocus` XMLs, stripped Cast screen + Daydream from `display_settings.xml`, pruned 6 Accessibility clutter prefs cleanly, hid dead `Mobile plan` stub.
  - **Module F:** tested `persist.sys.ui.hw` under `-gpu off` (kept `false`: `108,018 kB`, `libEGL_E=60` vs `true`: `108,334 kB`, `libEGL_E=72`), trimmed `DevelopmentSettings.smali` to 9 essential prefs + master switch (zero NPEs).
  - **Module G:** binary `resources.arsc` pruner (`prune_arsc_locales.py`, `VERIFY=OK`) pruned 10 core APKs keeping default + `en*` (`-14.55 MB` saved, `/system` `204.9M -> 190.4M`); `LatinIME.apk` 100% untouched (MD5 `540f5c9db162bbbc14b26a503ef2bf2f`).
  - **Module H (5-way final benchmark `m3_5_final_soak_20261227_110349`):** cold boot **`49.7s`** (2 consecutive warm boots: `52.4s`, `49.8s`), idle ActiveUsed `74.67 MB` (`195.33 MB` headroom), idle Total PSS `101.29 MB` (`168.71 MB` headroom), `Settings 1,831 ms`, `Dialer 1,833 ms`, `Calculator 1,414 ms`, `fatal=0 anr=0 native=0 strict=0 systemui=0`, `cacerts=174`, `tls12EnabledByDefault=True`.
  - **Integrity & disk:** `ORPHAN_EMU=NONE`, stock `system.img` SHA-256 unchanged (`792C3D008F8BDD94718516FC283394BF856F436B6DFBD7174B49D71CFCDE5158`), `..\artifacts\work\` cleaned, `..\artifacts\` = **`5,495.36 MB (5.367 GB)`**, `C:\` free = **`7.44 GB`**.

## 17. Completed: TassVE Workbench Final Polish (2026-12-27)

- All 15 UI/UX polish and display rendering fixes shipped in `emulator-ui/` (zero new `pubspec.yaml` dependencies; `scripts\checkpoint_avd.ps1` kept intact on disk; no Android ROM files touched):
  - Pill-based display stage replacing phone case/side buttons/bottom strip, exact `3:4` Fit (`ViewportScaleCalculator.computeFit`), animated accent glow backlight, calm dark idle placeholder, non-overflowing ROM slot popup (`#1`, `#6`–`#11`).
  - Empirical `#15` sharpness fix: removed `ClipRRect`/`AnimatedSwitcher`/`BoxShadow` saveLayers from live `CustomPaint`, added `Crisp`/`Bicubic`/`Smooth` `DisplayRenderMode` (`6.9x` sharper Laplacian variance at `513x684` `125%` DPI; remaining text softness is KitKat's raw `240x320` LDPI anti-aliasing at `13.32%` mid-tone pixels).
  - Clean pre-boot Dashboard (`#2`), removed subtitle (`#12`) & Checkpoints tab (`#13`), redesigned CPU Load & RAM Budget cards with header pills, horizontal bars, taller sparkline, and centered accent cutoff line (`#3`, `#4`).
  - Fixed stuck Screenshot `SnackBar` (`persist: false` + `3800ms`, `#5`) and added atomic JSON settings persistence at `..\artifacts\workbench_settings.json` with saveable/deletable custom hex swatches (`#14`).
- Gates: `flutter analyze` (0 issues), `flutter test` (`55/55` passed), `flutter build windows --debug` (succeeded), live `tassve_kk_mod` boot (`52.3s`), `VNC_BANNER=RFB 003.008`, `ORPHAN_EMU=NONE`.

## 18. Exact Next Atomic Step

1. **Split the GitHub repository cleanly** into the **Emulator repo** (`tassve-workbench` / `emulator-ui/`) and the **ROM repo** (`scripts/patches/`, ROM docs, M4.1+ work).
2. After the split, begin **Milestone 4.1 — Modern UI/UX Overhaul & Lean Custom/Essential Apps** on top of `tassve_kk_mod` (targeting bold/pixel-hinted LDPI font & crisp `120 dpi` icons to address the raw `240x320` anti-aliasing measured in `#15`).
3. Keep `..\backups\`, `..\artifacts\downloads\`, and `C:\Users\Un9\AppData\Local\Android\Sdk` untouched, and keep `emulator-ui/pubspec.yaml` dependency-free.
