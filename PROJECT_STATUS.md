# Project Status — TassVE Modern

Last updated: 2026-12-27 (TassVE Workbench Final Polish COMPLETE — all 15 UI/UX & rendering fixes shipped; next step: split repo into Emulator & ROM repos)

## Target Hardware Specifications

| Spec | Value |
| --- | --- |
| Model | Samsung Galaxy Mini Plus (`GT-S5570I`) |
| Codename | `tassve` |
| SoC | Broadcom BCM21553 |
| CPU / ISA | ARMv6 + VFP @ 832 MHz (**NO ARMv7, NO NEON**) |
| Usable RAM | ~270 MB |
| Internal Storage | 512 MB NAND (~180 MB `/data`) |
| Display | `240x320` px @ `120 dpi` (LDPI) |
| OS / API | Android 4.0.4 / API 15 |
| Base ROM | XDA `broadcomCM` CM9 Beta 5.1 MTD |
| Emulator Baseline | Android 4.0.3 / API 15 ARM goldfish on Emulator `28.0.25` (QEMU1) |

## Route A Constraints and Disk Budget

- **No full source build:** Do not download or compile the 20-30 GB CM9/AOSP source tree.
- **Total project disk budget:** Strictly `< 2.5 GB`.
- **Host disk status:** **7.44 GB free** on `C:\` after M3.5 (`..\artifacts\backups_m3_5\` `57.26 MB`, no duplicated `system-qemu.img`, temp `work\` dir cleaned). Isolated artifacts live in `..\artifacts\` (**5,495.36 MB / 5.367 GB** total).
- **Safety boundary:** `..\backups\` is strictly off-limits (irreplaceable stock NAND/EFS dumps including `bml15.img` and Nandroid backups).

## Milestone Checklist and Pass/Fail Gates

### M1.1 — Repo Scaffolding, Continuity Docs, and Host Audit (COMPLETE)

- [x] Create directory layout: `scripts/`, `docs/`, `tools/` (with `.gitkeep`), `emulator-ui/`, `patches/`.
- [x] Create strict `.gitignore` blocking binaries, archives, `backups/`, `artifacts/`, `tools/*` (except `.gitkeep` and scripts), SDK/AVD caches, and logs.
- [x] Create `README.md`, `PROJECT_STATUS.md`, and `HANDOFF.md`.
- [x] Run read-only host environment audit and record exact findings in `HANDOFF.md`.
- [x] Commit with `chore(m1.1): initialize tassve-workbench scaffolding and handoff docs` and push to `origin main` with zero binaries or backup files.

### M1.2 — Minimal API 15 SDK + Emulator 28.0.25 (QEMU1) Setup (COMPLETE)

- [x] **Gate:** Storage location confirmed (`..\artifacts\` on `C:\`) and total usage is **1,574.17 MB (1.537 GB)** `< 2.5 GB` (`11.79 GB` free on `C:\`).
- [x] **Gate:** Standalone Android Emulator `28.0.25` (Windows, QEMU1 `emulator-arm.exe`), API 15 ARM EABI goldfish system image (`r02`), `platforms\android-15`, and copied ADB `33.0.3` installed in `..\artifacts\legacy-sdk\` without modifying `C:\Users\Un9\AppData\Local\Android\Sdk`.
- [x] **Gate:** Constrained AVD `tassve_ics_base` (`240x320`, `120 dpi`, `hw.ramSize=270`, `disk.dataPartition.size=180M`, `512M` `sdcard.img`) boots headlessly on QEMU1 and reports `sys.boot_completed=1` over ADB in `42s`.
  - **Working launch flags:** `-avd tassve_ics_base -engine classic -port 5554 -memory 270 -gpu off -no-audio -no-boot-anim -sdcard <avd>\sdcard.img -no-window`
  - **Note on RAM floor:** Emulator `28.0.25` clamps `hw.ramSize=270` / `-memory 270` up to `340 MB` (`MemTotal: 341560 kB`) in `hardware-qemu.ini`.
  - **Note on ADB:** With `emulator-5554` not auto-discovered by ADB `33.0.3` alongside a USB device (`0123456789ABCDEF`), `adb connect 127.0.0.1:5555` attaches cleanly.
  - **Note on `/sdcard`:** `mmcblk0` (512 MiB) is detected by kernel (`goldfish_mmc`), though `df` did not show `/mnt/sdcard` auto-mounted by `vold` on this headless `r02` boot (revisit in M1.3).

### M1.3 — Baseline Telemetry Capture (COMPLETE — Milestone 1 COMPLETE)

- [x] **Gate:** Cold boot time (`39.2 s`), RAM (`MemTotal 341,560 kB` / `MemFree 146,240 kB` / `Cached 87,308 kB` / `Total PSS 129,410 kB`), `/system` (`161M/775M`), `/data` (`6M/174M`), `/cache` (`1M/64M`), `/mnt/sdcard` (`24K/509M`), `dalvik.vm.heapsize=64m`, idle CPU (`9%` in `top`), and validated `240x320` PNG screenshot captured from unmodified baseline AVD.
- [x] **Gate:** Baseline Metrics table below populated, M2 interface spec documented in [docs/baseline_m1.md](docs/baseline_m1.md), and clean disk checkpoint `m1_clean` (`22.28 MB`) saved via `scripts/checkpoint_avd.ps1`.

### M2 — Material 3 Desktop Emulator Workbench (COMPLETE)

- [x] **M2.1 — Workbench Shell, Theme Engine & QEMU Control Plane (COMPLETE):**
  - Windows-only Flutter `3.50.3` Material 3 app (`tassve_workbench`) scaffolded in `emulator-ui/` (default Dark mode, `#8E16DE` purple seed, animated Dark/Light + 6 curated swatches + custom 6-digit hex picker, compact `NavigationRail`, always-pinned GT-S5570I phone stage with `2x`/`3x` clamped `3:4` viewport, 4 workspace tabs with `AnimatedSwitcher`).
  - `WorkspacePathResolver`, `EmulatorProcessService` (`scripts\launch_emu.ps1` / `stop_emu.ps1` lifecycle + graceful exit shutdown), and persistent authenticated `QemuConsoleClient` (`127.0.0.1:5554`, silent token read from `%USERPROFILE%\.emulator_console_auth_token`).
  - Verified live `EV_KEY` + `EV_SYN:0:0` key names against QEMU1 `28.0.25` (`event codes EV_KEY` + `qwerty.kl`; all 6 return `OK` in `0–1 ms`):
    - Power: `KEY_POWER` (Linux `116`, API `26`)
    - Volume Up: `KEY_VOLUMEUP` (Linux `115`, API `24`)
    - Volume Down: `KEY_VOLUMEDOWN` (Linux `114`, API `25`)
    - Menu: `KEY_MENU` (Linux `139`, API `82`)
    - Home: `KEY_HOME` (Linux `102`, API `3`)
    - Back: `KEY_BACK` (Linux `158`, API `4`)
    - Sync terminator: `EV_SYN:0:0` (`EV_SYN:SYN_REPORT:0` rejected by QEMU1: no aliases defined for `EV_SYN`)
  - Gates passed: `flutter analyze` (0 issues), `flutter test` (12/12 passed), `flutter build windows --debug` (succeeded), live Dart `QemuConsoleClient` verification (6/6 buttons + `avd status` `OK`, 0 leftover emulator processes).
  - **M2.1 UI & Window Polish:**
    - Balanced 2×2 `DashboardTab` grid (zero scrolling at 16:9): custom-painted animated radial arc gauges for CPU Load (`9%`, BCM21553/ARMv6/1 Core/832 MHz chips, Usr/Sys/Idle pills, M2.3 sparkline bar) and RAM Budget (`126 MB PSS / 270 MB cap` with amber `70 MB` virtual GPU headroom marker vs `340 MB` QEMU1 floor), compact Storage bars, and Active Session summary.
    - Vivid accent theming via `DynamicSchemeVariant.fidelity` across Dark/Light themes (active `NavigationRail` pill, `2x`/`3x` toggle, radial gauges, progress bars, card icon badges/borders, and accent-rimmed phone viewport; green strictly on `Running` status pill).
    - Native Win32 16:9 client-area aspect-ratio lock (`win32_window.cpp` `WM_SIZING` across all 8 edges/corners + `WM_GETMINMAXINFO` min `1120x630`, default launch client area `1280x720`; default Flutter icon kept).
    - M2.2-ready bezel & input: slim QEMU console feedback strip moved below bezel (viewport stays clear for `fb0`), plus desktop keyboard shortcuts (`Esc` Back, `Home` Home, `M` Menu, `P` Power, `↑`/`=`/`+` Vol+, `↓`/`-` Vol−; auto-disabled while typing in a `TextField`).
- [x] **M2.2 — Live Framebuffer & Touch Input (COMPLETE):**
  - **ADB native `framebuffer:` service (`127.0.0.1:5037`, `host:transport:<serial>` -> `framebuffer:`):**
    - Verified binary `fbinfo` header (`version=1`, `52 bytes`, 13 LE `uint32`s): `bpp=16` (`RGB565`), `size=153600`, `width=240`, `height=320`, `R:11/5`, `G:5/6`, `B:0/5`, `A:0/0`. Streams immediately with no 1-byte ack (one frame per TCP connection, clean active front buffer).
    - Measured performance: Python probe `6.14 fps` avg (`136.0–207.4 ms`, `avg 162.8 ms`); live Dart `AdbFramebufferClient` `4.82–5.49 fps` (`decodeMs: 14.49–15.02 ms`) with idle-frame deduplication (`11–13` redundant frames skipped per `13–15` captured).
    - `ScreenStreamSource` + `AdbFramebufferClient` in `emulator-ui/lib/services/screen_stream_service.dart`: reusable RGB565/RGBA8888/BGRA8888 -> RGBA8888 buffers, strict `ui.Image.dispose()` hygiene on swap/stop/dispose, automatic lifecycle tied to `EmulatorState.running`, and backoff auto-recovery.
  - **QEMU1 touch & drag input (`127.0.0.1:5554`, serialized `_serialQueue`, `tcpNoDelay: true`):**
    - Verified sequence on `/dev/input/event0` (`qwerty2`):
      - Down: `event send EV_ABS:ABS_X:<x> EV_ABS:ABS_Y:<y> EV_KEY:BTN_TOUCH:1 EV_SYN:0:0`
      - Move: `event send EV_ABS:ABS_X:<x> EV_ABS:ABS_Y:<y> EV_SYN:0:0`
      - Up: `event send EV_ABS:ABS_X:<x> EV_ABS:ABS_Y:<y> EV_KEY:BTN_TOUCH:0 EV_SYN:0:0`
    - Interactive `PhoneStage` viewport: `AnimatedSwitcher` into crisp `FilterQuality.none` `CustomPainter`, clamped `0..239 x 0..319` mapping, throttled moves (`>= 25 ms` & `>= 2 px`), accent touch dot/ring, and live stream telemetry (`Live • 240×320 • X.X fps`) in bottom status strip.
  - **1-click instant PNG screenshots (`ScreenshotService`):**
    - Encodes active `ui.Image` directly via `toByteData(format: ui.ImageByteFormat.png)` to `..\artifacts\screenshots\tassve_YYYYMMDD_HHMMSS.png` (zero guest `/sdcard` roundtrip), with buttons in both `PhoneStage` top bar and `ToolsTab`, plus floating `SnackBar` with "Open Folder" action.
  - **Gates passed:** `flutter analyze` (`No issues found!`), `flutter test` (`25/25` passed), `flutter build windows --debug` (succeeded), live E2E (`LIVE_SWIPE_DIFF=68.80%`, `LIVE_KEY_OK=true latencyMs=2`, valid `240x320` PNG `42,170 bytes`, `ORPHAN_EMU=NONE`).
- [x] **M2.2b — High-FPS Host-Side Screen Transport (COMPLETE):**
  - **Step 1 Benchmarks (`emulator-arm.exe` `28.0.25`, `-engine classic`):**
    - **Option A — Headless QEMU1 VNC (`-no-window -qemu -vnc 127.0.0.1:0`, `-gpu off`) [CHOSEN]:** RFB `003.008` compiled in (`SecurityType=None`), exact native `240x320`, `28.79 fps` full-frame pull (`avg 34.58 ms`), `24.24 fps` incremental drag (`avg 22 KB/update`), `0 bytes/s` idle, zero stray windows (`MainWindowHandle=0`).
    - **Option B — Off-screen window + Win32 capture (`-no-skin -fixed-scale`, `-gpu off`) [REJECTED]:** Raw `PrintWindow(PW_CLIENTONLY | PW_RENDERFULLCONTENT)` `60.26 fps` (`16.59 ms`), `BitBlt` `1424 fps` (`0.70 ms`), but spawns 4+ visible windows (DPI-scaled `192x256` emulator, `ToolControlsWindow`, `"Windows 32-bit Deprecation"` and `"Recommended AVD"` popups) + Qt warning spam.
    - **GPU A/B:** `-gpu swiftshader_indirect` and `-gpu host` booted (`33.6–33.9 s`) but rendered `0.0%` non-black pixels and timed out on VNC (GL surfaces bypass `goldfish_fb`). Kept **`-gpu off`**.
  - **Implementation (`emulator-ui/lib/services/vnc_screen_stream_client.dart`, `scripts/launch_emu.ps1`):**
    - Updated `scripts/launch_emu.ps1` to append `-qemu -vnc 127.0.0.1:<display>` in headless mode (`display = max(0, (Port - 5554) / 2)`, so port `5554` -> `127.0.0.1:5900`).
    - Pure Dart RFB 3.8 client (`VncScreenStreamClient`) supporting `Raw` (`RGBX32` LE with forced alpha `255`, `RGB565` LE, generic true-color), `CopyRect` (overlap-safe), `DesktopSize`, pipelined incremental requests, idle FPS decay timer, automatic reconnect, and strict `ui.Image.dispose()` hygiene. Kept `AdbFramebufferClient` as fallback/diagnostic transport.
    - Set `VncScreenStreamClient` as default in `EmulatorProcessService`; status strip now shows `Live (VNC) • 240×320 • XX.X fps`.
  - **Gates passed:** `flutter analyze` (`No issues found!`), `flutter test` (`31/31` passed), `flutter build windows --debug` (succeeded), live active-motion E2E (`VNC_FRAME0=240x320 nonBlack=94.4%`, `VNC_IDLE_CHECK=decodedDelta:0`, `VNC_UNLOCK_DIFF=68.37%`, `VNC_ACTIVE_3S=decoded:78 avgFps:25.85 liveFps:28.51 capMs:0.70 decodeMs:0.88`, valid `240x320` PNG `48,439 bytes`, `MAIN_WINDOW_HANDLE=0`, `ORPHAN_EMU=NONE`).
- [x] **M2.3 — Live Telemetry, Logcat & Checkpoints UI (COMPLETE — Milestone 2 COMPLETE):**
  - **Single persistent 1 Hz telemetry pipe (`emulator-ui/lib/services/telemetry_service.dart`):**
    - One persistent `adb -s <serial> shell` loop using pure Bourne `case` syntax, `read -r line < /proc/stat`, `cat /proc/meminfo`, and plain `df` every 5s (zero per-second `adb` forking; zero `[`/`test`/`$((...))` quirks on Android 4.0.3 `mksh`).
    - Linux 2.6 / ICS parsers (`TelemetryParser`): delta `/proc/stat` CPU (`totalBusyPct`, `userPct`, `systemPct`, `idlePct` clamped `0..100`), `/proc/meminfo` without `MemAvailable` (`activeUsedMb = MemTotal - MemFree - Buffers - Cached`), and Toolbox `df` (`K`/`M`/`G` units).
  - **Live 2×2 `DashboardTab`:** Top-right live pill (`Live • 1 Hz`), animated CPU radial gauge + `CustomPainter` 60s rolling sparkline, RAM radial gauge preserving aligned `270 MB` ceiling tick + orange `70 MB` reserve (dynamic amber `>= 230 MB` / red `>= 270 MB` arc tint), live Storage bars (`/system`, `/data`, `/cache`, `/mnt/sdcard`), and real-time Active Session (State, live VNC FPS, `mm:ss` uptime, boot time, serial, QEMU console).
  - **Filterable `LogcatTab` (`lib/services/logcat_service.dart`, `lib/ui/tabs/logcat_tab.dart`):** Persistent `adb -s <serial> logcat -v threadtime` (no `-T` on API 15), bounded 3,000-line queue, 50 ms coalesced updates, `V/D/I/W/E` level filter, tag/keyword search, Pause/Resume, Auto-scroll, Clear View + `logcat -c`, click-to-copy, and Export to `..\artifacts\logs\logcat_YYYYMMDD_HHMMSS.txt`.
  - **Checkpoints UI (`lib/services/checkpoint_service.dart`, `lib/ui/tabs/checkpoints_tab.dart`):** Scans `..\artifacts\checkpoints\`, validates `metadata.json` SHA256 manifests, wires Save/Restore/Delete to `scripts\checkpoint_avd.ps1` (cleanly stops emulator if running, protects `m1_clean`).
  - **Tools utilities (`ToolsTab`):** Kept QEMU Console Ping, Hardware Keys table, and 1-Click Screenshot; added **Install APK** (`Browse` via PowerShell OpenFileDialog + `adb -s <serial> install -r`) and **Send Text** (escaped ASCII via `adb -s <serial> shell input text`).
  - **Gates passed:** `flutter analyze` (`No issues found!`), `flutter test` (`41/41` passed), `flutter build windows --debug` (succeeded), live E2E (`7` consecutive 1 Hz ticks; CPU reacted `2.0% -> 46.6%` on Menu key; `mem=102.5–102.9/333.6M free:144.4–145.6M cache:85.5–86.5M`; `DF_LIVE` 4/4 mounts; `LOGCAT_LIVE: total=697 threadtime=697 warnPlus=275`; `CHECKPOINT_LIVE: m1_clean (22.28 MB) manifestValid=true protected=true`; `ORPHAN_EMU=NONE`, `LEAKED_ADB=NONE`).

- [x] **M2.4 — Multi-ROM Slot System & Android 4.4.4 KitKat (API 19) Baseline Slot (COMPLETE):**
  - **Isolated API 19 SDK (`..\artifacts\legacy-sdk\`):** Downloaded & extracted official `sysimg_armv7a-19_r03.zip` (`system.img` `550.00 MB`, `userdata.img` `200.00 MB`, `ramdisk.img`, `kernel-qemu`, `source.properties`) and `android-19_r04.zip` (`android.jar`, `source.properties`); deleted `..\artifacts\downloads_m24\`.
  - **Constrained KitKat AVD (`tassve_kk_base`):** `240x320` @ `120 dpi`, `hw.cpu.arch=arm`, `ncore=1`, `hw.ramSize=270` (`339,048 kB` floor), `vm.heapSize=48` (runtime `64m`), `disk.dataPartition.size=180M`, dedicated `512M` `sdcard.img`.
  - **Multi-slot scripts & migration:** Seeded `..\artifacts\avd\slots.json` (ICS + KitKat baseline slots, auto-generated if absent). Added `-AvdName` to `scripts\launch_emu.ps1` and `scripts\checkpoint_avd.ps1`, bumped `capture_baseline.ps1` default boot timeout to `300s`, and migrated `m1_clean` to `..\artifacts\checkpoints\tassve_ics_base\m1_clean\` (SHA256 verified).
  - **Flutter Workbench ROM Slot System (`emulator-ui/`):** Added `SlotService` (`switchSlot`, `cloneSlot`, `deleteSlot`, atomic `slots.json` write, lock-while-running guard, baseline/active delete protection, AVD disk usage), per-slot `CheckpointService` isolation (`m1_clean` + `kk_clean` protected), compact Phone Stage ROM Slot selector chip (locked with tooltip while running), Dashboard Active Session slot/API badge, and **Slots & Checkpoints** management UI with clone dialog.
  - **KitKat API 19 parser fix:** Added `/storage/sdcard` fallback alias to `TelemetryParser.parseAndroidDf` (API 19 mounts SD card at `/storage/sdcard` rather than `/mnt/sdcard`).
  - **Verified gates:** `flutter analyze` (`No issues found!`), `flutter test` (`49/49` passed), `flutter build windows --debug` (succeeded), live KitKat E2E (`COLD_BOOT_S=69.8`, `uid=0(root)`, SDK `19`, Android `4.4.4`, `ro.config.low_ram=true`, VNC `28.41 fps` full pull / `32.31 fps` active drag, `KK_SWIPE_DIFF=89.98%`, `KEY_MENU` `0.15 ms`, `4,002` logcat lines / `1,999` `threadtime`, `240x320` screenshot `18,645 bytes`, `ORPHAN_EMU=NONE`, `kk_clean` `246.00 MB` saved). Full comparison: [docs/baseline_m2_4_kitkat.md](docs/baseline_m2_4_kitkat.md).

### M3 — Under-the-Hood Optimization (COMPLETE)

- [x] **M3.1 — Deep KitKat Audit & Optimization Blueprint (COMPLETE):** read-only audit of `tassve_kk_base` via `scripts/audit_kitkat.ps1`; report in [docs/m3_audit_kitkat.md](docs/m3_audit_kitkat.md).
  - Idle RAM: `MemFree 154,924 kB`, Used RAM `105,438 kB` (`88,106 kB` used PSS). Top PSS: `system` 16,928, `zygote` 16,637, `systemui` 15,842, `launcher` 11,012, `phone` 7,745 kB.
  - `/system` `261.9M / 541.9M` ext4; `/data` `14.9M / 177.0M`. `system.img` = `576,716,800 B` (550 MiB) raw non-sparse ext4.
  - Hybrid ODEX: `92` `.odex` files present AND `classes.dex` still inside every probed jar/apk (no deodex needed; delete sibling `.odex` after patching).
  - Keylayout: `qwerty2` uses `/system/usr/keylayout/qwerty.kl`, `key 139 MENU` is the remap target. `preferred_network_mode=0`; no `ro.telephony.*`/LTE props set. `156` CA certs. `ro.kernel.android.checkjni=1`. No CM11 ZIP in `..\artifacts\downloads\`.
- [x] **M3.2 — Isolated Writable `tassve_kk_mod` Slot, Benchmark Harness & Bytecode Toolchain (COMPLETE):**
  - **M3.1 quirks fixed:** `scripts/launch_emu.ps1` now detaches via CIM `Win32_Process.Create` (`ShowWindow=0`, transient `..\artifacts\emu_launch_cmd.cmd`) to escape shell `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE` (`0x2000`). Unified single-serial ADB policy (`emulator-<port>` preferred; never `adb connect` TCP while `emulator-<port>` is listed offline; disconnect duplicate TCP) applied across `launch_emu.ps1`, `stop_emu.ps1`, `audit_kitkat.ps1`, `capture_baseline.ps1`, and Flutter `EmulatorProcessService` (`flutter analyze` 0 issues, `54/54` tests, debug build OK).
  - **Writable mod slot (`tassve_kk_mod`):** cloned from `tassve_kk_base`, registered in `slots.json` (`isBaseline: false`), with private `system-qemu.img` (`550 MiB`). Empirical test proved QEMU1 `28.0.25` persists `/system` writes **only** when `<avd>\system-qemu.img` exists **and** `-writable-system` is passed (`launch_emu.ps1` enables this automatically only for slots with `system-qemu.img`). Reboot persistence verified (`/system/.m3_2_write_test`), marker cleaned, bit-identical `system-qemu.img` restored, stock `legacy-sdk` `system.img` SHA256 unchanged (`792C3D008F8BDD94718516FC283394BF856F436B6DFBD7174B49D71CFCDE5158`), checkpoint `mod_clean` (`246 MB`) + `system_stock_manifest.json` saved.
  - **Benchmark harness (`scripts/bench_rom.ps1`) + TLS probe (`scripts/TlsProbe.smali`):** unmodified `tassve_kk_mod` baseline (`m3_2_kk_unmodified_20261227_060007.{json,md}`): cold boot **`52.2 s`**, idle ActiveUsed **`77.25 MB`** (`192.75 MB` headroom vs `270 MB`), idle Total PSS **`107.64 MB`** (`162.36 MB` headroom), app launches (`Settings` `2234 ms`, `Dialer` `1903 ms`, `Calculator` `1546 ms`, `Launcher` `0 ms`), post-stress ActiveUsed **`93.66 MB`** / Total PSS **`124.69 MB`** / LMK kills **`0`**, crashes (`fatal=0`, `anr=0`, `native=0`, `strict=4`, `systemui=0`, `loops=9`), `cacerts=156`, `enabled=[SSLv3, TLSv1]`, `supported=[SSLv3, TLSv1, TLSv1.1, TLSv1.2]`, `tls12EnabledByDefault=false`.
  - **Bytecode toolchain (`..\artifacts\tools\`, OpenJDK `26.0.1`):** `baksmali-3.0.10-fat.jar` (4.24 MB) + `smali-3.0.10-fat.jar` (5.14 MB) verified round-trip on `conscrypt.jar` (`--api 19`, DEX `035`, `334,740 B`); `apktool_2.12.1.jar` (24.73 MB, default `aapt2`) verified round-trip on `TeleService.apk` (`2,119,231 B`, `233` entries, `classes.dex` + `resources.arsc`). Removed `apktool_3.0.3.jar` after it failed to link API 19 `framework-res.apk` attributes (`android:sharedUserId not found`).
- [x] **M3.3 — Tier 1 (COMPLETE):** idempotent PowerShell suite under `scripts/patches/m3_3/` (`apply_m3_3.ps1`, Modules A–E, `CaProbe.smali`) applied to `tassve_kk_mod` only; full report in [docs/m3_3_tier1_results.md](docs/m3_3_tier1_results.md).
  - **Module A (Dalvik/CheckJNI):** `dalvik.vm.checkjni=false` turns runtime CheckJNI **`OFF`** (even though QEMU cmdline sets `ro.kernel.android.checkjni=1`); tuned 270 MB Dalvik heap + `ro.hwui.*` caches + `persist.sys.strictmode.disable=true` + `0.5x` animation scales (`StrictMode` hits `4 -> 0`).
  - **Module B (Debloat):** removed **47** safe bloat files (**`24.45 MB`** freed, `/system` `261.9M -> 237.5M`), disabled `com.android.music` (`printspooler` and `music` gone from idle PSS). Note for M3.5: non-fatal `RemotePrintSpooler` `TimeoutException` once at boot.
  - **Module C (Kernel VM/LMK/IO):** installed `/system/etc/tassve_tune.sh` hooked from `/system/etc/init.goldfish.sh` (detached post-boot re-apply sets `sys.tassve.tuned=1`); verified live `minfree=2048,3072,4096,5120,6144,8192`, `vfs_cache_pressure=50`, `swappiness=0`, `dirty=10/3`, `min_free_kbytes=2048`, `mtdblock0/1/2` + `mmcblk0` = `[noop]`.
  - **Module D (Key 139 -> Recents):** remapped `key 139 MENU -> APP_SWITCH` in `qwerty.kl` and `Generic.kl`; verified `input keyevent 82` still unlocks Keyguard, physical Left bezel opens `com.android.systemui/.recent.RecentsActivity` (`m3_3_recents.png`), long-press Home stays clean.
  - **Module E (Modern CA roots):** added **18** non-expired modern root CAs (`156 -> 174`, collision-safe SHA-256 check, zero overwrites); `CaProbe` confirmed `ACCEPTED_ISSUERS=174` with `18/18` matched and zero SSL/KeyStore errors.
  - **Benchmark (`m3_3_kk_tier1` vs `m3_2_kk_unmodified`):** boot **`52.2 -> 49.8 s`**, idle ActiveUsed **`77.25 -> 74.34 MB`** (`195.66 MB` headroom), idle Total PSS **`107.64 -> 105.39 MB`**, Dialer **`1903 -> 1500 ms`**, Calculator **`1546 -> 1202 ms`**, post-stress ActiveUsed **`93.66 -> 91.07 MB`** / Total PSS **`124.69 -> 120.81 MB`**, `fatal=0 anr=0 native=0 strict=0 systemui=0 loops=9`, `ORPHAN_EMU=NONE`, stock `system.img` SHA256 unchanged, checkpoint `m3_3_tier1` saved (`246 MB` + `system_m3_3_manifest.json`).
- [x] **M3.4a — Boot-Classpath Engine (`conscrypt.jar` + `services.jar`) (COMPLETE):** context-verified patch suite under `scripts/patches/m3_4/` (`apply_m3_4a.ps1`, `00_backup_m3_4a.ps1`, `rollback_m3_4a.ps1`, `01_conscrypt_tls12.ps1`, `02_services_engine.ps1`, `TlsLiveProbe.smali`, `TrustAllTm.smali`); full report in [docs/m3_4a_core_engine.md](docs/m3_4a_core_engine.md).
  - **ODEX & backup:** verified 75/75 `.odex`-paired archives contain `classes.dex`; backed up 2 JARs + 73 dependent `.odex` (`37.25 MB`) to `..\artifacts\backups_m3_4a\`; deleted 73 dependent `.odex` (kept `core.odex`, `core-libart.odex`), freeing `35.9 MB` on `/system` (`237.5M -> 201.6M`); `/data` `45.3M / 177.0M`.
  - **TLS 1.2 default (`conscrypt.jar`):** registered 14 OpenSSL `1.0.1e` GCM/SHA-256/SHA-384 cipher suites in `NativeCrypto`, set `getDefaultProtocols()` to `["TLSv1", "TLSv1.1", "TLSv1.2"]` (kept `SSLv3` in `getSupportedProtocols()` for OkHttp fallback), reordered 27 default ciphers with ECDHE+GCM first, added `CipherSuite.getByName()` null-guards in `OpenSSLServerSocketImpl` & `OpenSSLSocketImpl`. Verified live: `TlsProbe` `tls12EnabledByDefault=True`, `https://example.com` `HTTP_CODE=200` `TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256`, `www.google.com:443` `TLSv1.2` `TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256`, local Python TLS 1.2-only server `10.0.2.2` `TLSv1.2` `ECDHE-RSA-AES128-GCM-SHA256`.
  - **Memory & boot engine (`services.jar`):** aligned `ProcessList.mOomMinFreeLow` (`[8,12,16,20,24,32] MB`) + `updateOomLevels()` baseline (`300 -> 350 MB` so `oom 39751 -> 32768 kB`, `restore limit 13250 -> 10922 kB`); lowered `MAX_CACHED_APPS` (`24 -> 6`, `empty=4`, `cached=2`), `MAX_EMPTY_TIME` (`30m -> 5m`), `TRIM_CRITICAL_THRESHOLD` (`3 -> 1`), `TRIM_LOW_THRESHOLD` (`5 -> 2`) in both `ProcessList` and `AMS`; short-circuited `AssetAtlasService.<init>()` on `low_ram` (eliminated `768x768` `2.25 MB` GraphicBuffer leak); guarded `PrintManagerService.systemRuning()` and fast-failed `RemotePrintSpooler.bindLocked()` (`PrintSpooler` hits `0`, 10s boot stall gone). Verified live via 6-app pressure test (`empty #5` / `cached #3` kills, `mLastMemoryLevel=0`, `STRESS_CRASHES=0`).
  - **Benchmark (`m3_4a_core_engine` vs `m3_3_kk_tier1` vs `m3_2_kk_unmodified`):** boot `52.2 -> 49.8 -> 47.6 s`, idle ActiveUsed `77.25 -> 74.34 -> 72.22 MB` (`197.78 MB` headroom), idle Total PSS `107.64 -> 105.39 -> 102.56 MB`, post-stress ActiveUsed `93.66 -> 91.07 -> 80.22 MB` (`-13.44 MB`), post-stress Total PSS `124.69 -> 120.81 -> 109.06 MB` (`-15.63 MB`), `fatal=0 anr=0 native=0 strict=0 systemui=0`, `ORPHAN_EMU=NONE`, stock `system.img` SHA256 unchanged.
- [x] **M3.4b — App-layer & UI Framework Optimizations (COMPLETE):** context-verified patch suite under `scripts/patches/m3_4/` (`00_backup_m3_4b.ps1`, `rollback_m3_4b.ps1`, `_common_m3_4b.ps1`, `03_systemui_opt.ps1`, `04_launcher_opt.ps1`, `05_telephony_settings_opt.ps1`, `06_essential_ui_apps_opt.ps1`, `apply_m3_4b.ps1`); full report in [docs/m3_4b_ui_apps.md](docs/m3_4b_ui_apps.md).
  - **APK signing verified:** `Repack-ApkPreservingOriginal` (preserving original `META-INF` + `AndroidManifest.xml`, `ZIP_STORED` 4-byte-aligned `resources.arsc`) accepted cleanly by KitKat `PackageManagerService` across `SystemUI`, `Launcher2`, `TeleService`, `Settings`, and `framework-res` (`sigerr=0`, `fatal=0`).
  - **`SystemUI.apk`:** `ImageWallpaper` clamped to `240x320` `RGB_565` (`format=4`, 20x smaller buffer vs `960x800` `RGBX_8888`) with center-crop downscale + skipped unscaled offset shift; `NetworkController` maps `DATA_4G`/`DATA_LTE` -> `DATA_3G`; `RecentTasksLoader$3` capped `21 -> 8`; Recents dimens `164x145dp -> 120x100dp`. Result: `ImageWallpaper` Ashmem `2,430 -> 106 kB (-95.6%)`, `com.android.systemui` idle PSS `15,895 -> 13,032 kB` (`12,084 kB` final).
  - **`Launcher2.apk`:** `Workspace.setWallpaperDimension` `2.0f -> 1.0f`, `IconCache` native `120 dpi` LDPI instead of `160 dpi` MDPI, `AppsCustomizePagedView` offscreen `LAYER_TYPE_HARDWARE` disabled (`8,787 kB` idle / `8,568 kB` post-drawer / `7,790 kB` final).
  - **`TeleService.apk` + `Settings.apk` + `build.prop`:** stripped ALL 4G/LTE/CDMA/EvDo/Global options from `arrays.xml` (verified `3G=0`, `2G=1` switching), added `ro.telephony.default_network=0`, `telephony.lteOnGsmDevice=0`, `telephony.lteOnCdmaDevice=0`, and removed dead `Printing` header from `settings_headers.xml` (`Printing visible: False`).
  - **`framework-res.apk`:** binary `resources.arsc` patch (`0x521674`, `0x521684`) shrunk `thumbnail_height`/`thumbnail_width` (`164x145dp -> 120x100dp`, ~49% smaller bitmaps). Smoke tests passed for Dialer, Contacts, Calculator, LatinIME typing, and Recents.
  - **4-way benchmark (`m3_4b_ui_apps` vs `m3_4a` vs `m3_3` vs `m3_2`):** idle ActiveUsed `77.25 -> 74.34 -> 72.22 -> 70.90 MB` (`199.10 MB` headroom), idle Total PSS `107.64 -> 105.39 -> 102.56 -> 99.13 MB` (`170.87 MB` headroom), post-stress ActiveUsed `93.66 -> 91.07 -> 80.22 -> 75.94 MB` (`-18.9%`), post-stress Total PSS `124.69 -> 120.81 -> 109.06 -> 102.48 MB` (`-17.8%`), `fatal=0 anr=0 native=0 strict=0 systemui=0`, `ORPHAN_EMU=NONE`, stock `system.img` SHA-256 unchanged.
- [x] **M3.5 — Pre-existing ROM bug elimination, hardware/settings purge, locale pruning & final M3 soak (COMPLETE — ALL OF MILESTONE 3 COMPLETE):** full report in [docs/m3_5_bugfix_soak_results.md](docs/m3_5_bugfix_soak_results.md); replay suite `scripts/patches/m3_5/` + top-level `scripts/patches/apply_m3_all.ps1` (`M3.3 -> M3.4a -> M3.4b -> M3.5`).
  - **Module A (Residual bloat/live wallpapers):** uninstalled 7 `/data/app` SDK/debug/live-wallpaper APKs (`ApiDemos`, `CubeLiveWallpapers`, `GestureBuilder`, `SmokeTest`, `SmokeTestApp`, `SoftKeyboard`, `WidgetPreview`; `-6.25 MB` on `/data`), removed `android.software.live_wallpaper.xml` and empty `/system/tts`.
  - **Module B (`Fallback.apk`):** removed `/system/app/Fallback.apk` (`"Unsupported action"` priority `-1000` stub shown in `DocumentsUI` `ACTION_GET_CONTENT image/*` below Gallery).
  - **Module C (`Launcher2` widget clip):** tightened `workspace_cell_height_port` `100->70dp`, `bottom_padding` `62->70dp`, icon paddings, and added `clipChildren`/`clipToPadding=true`; clean-repacked (`Repack-M35ApkClean`, `15.43 MB`, `381` entries). `Analog clock` bottom bound `313 -> 264 px` (strictly above `dock_divider` `[0,268][240,273]`).
  - **Module D (Long-press Home):** patched `framework-res.apk` `config_longPressOnHomeBehavior` (`0x010e0028`) `1 -> 0`. Verified short Home -> Launcher, long-press Home -> no Recents, Left Key 139 -> Recents.
  - **Module E (Hardware/Settings/A11y purge):** disabled Daydream (`config_dreamsSupported`/`EnabledByDefault=false`), trimmed `jazzhand` & `camera.autofocus` permission XMLs, stripped Cast screen + Daydream from `display_settings.xml`, pruned 6 Accessibility clutter prefs cleanly (kept `Large text`, `Power button ends call`, `Auto-rotate screen`), hid dead `Mobile plan` stub.
  - **Module F (Developer Options):** empirically tested `persist.sys.ui.hw` under `-gpu off` (`false` kept: `108,018 kB`, `libEGL_E=60` vs `true`: `108,334 kB`, `libEGL_E=72`), persisted `0.5x` scales + standard 270 MB process limit, trimmed `DevelopmentSettings.smali` to 9 essential prefs + master switch (zero NPEs).
  - **Module G (System locale pruning):** binary `resources.arsc` pruner (`prune_arsc_locales.py`, full round-trip `VERIFY=OK`) pruned 10 core APKs keeping default + `en*` (`-14.55 MB` saved, `/system` `204.9M -> 190.4M`); `LatinIME.apk` 100% untouched (MD5 `540f5c9db162bbbc14b26a503ef2bf2f`).
  - **Module H (Cold-boot, benchmark & soak):** 2 consecutive warm boots confirmed `52.4s` / `49.8s`, final benchmark `49.7s` (`m3_5_final_soak_20261227_110349`), idle ActiveUsed `74.67 MB`, Total PSS `101.29 MB`, `Settings 1,831 ms`, `fatal=0 anr=0 native=0 strict=0 systemui=0`, `cacerts=174`, `TLSv1.2 default=True`. `ORPHAN_EMU=NONE`, stock `system.img` SHA-256 unchanged.
  - *M5 Hardware Queue:* Broadcom `2.6.35.7` zram/LZO/swappiness/scheduler, VideoCore IV HWUI/`AssetAtlasService`, ARMv6 OpenSSL GCM vs TLS 1.3 proxy, `/sd-ext` offload, and mandatory ARMv6+VFP binary instruction gate.

Original M3 gates (still apply to M3.5):

- [ ] **Gate:** Debloat list, LowMemoryKiller/Dalvik tuning, updated CA certificates, static ARMv6 TLS 1.3 local proxy, and `/sd-ext` offloading implemented and tested on emulator.
- [ ] **Gate:** Automated ARMv6 instruction verification gate passes with zero ARMv7 or NEON instructions in any native binary/library.

### TassVE Workbench Final Polish (COMPLETE — 2026-12-27)

- [x] **Section A (Stage Redesign, Fit & Blur Fix — #1, #6, #7, #8, #9, #10, #11, #15):**
  - Fixed ROM slot dropdown `PopupMenuButton` RenderFlex overflow (#1): explicit `280..380px` constraints + `Expanded` + `TextOverflow.ellipsis` on slot title/subtitle.
  - Replaced skeuomorphic phone case/bezel & side buttons with sleek Material 3 pill stage (#8, #10): compact top pill toolbar (Start/Stop/Restart/Screenshot/ROM Slot; removed `1x/2x/3x/Fit` & `Sharp/Smooth` toggles), floating exact `3:4` Fit display surface with animated accent-colored backlight glow (#9), calm uniform dark idle placeholder with minimal icon/status (#6, #7), and bottom pill hardware dock with inline keyboard shortcut badges (removed bottom status strip #10).
  - Replaced hardcoded `chromeHeight` guess with direct `Expanded` + `LayoutBuilder` `ViewportScaleCalculator.computeFit` (#11) — zero overflow and zero side pillars at `1120x630`, `1280x720`, and `1920x1080`.
  - **#15 empirical sharpness audit:** removed `ClipRRect`, `AnimatedSwitcher`, and parent `BoxShadow` saveLayer from the live `CustomPaint` surface; wired `DisplayRenderMode` (`Crisp` `FilterQuality.none`, `Bicubic` `FilterQuality.high`, `Smooth` `FilterQuality.low`). At `1280x720@1.25x` (`513x684` physical), `Crisp` is `6.9x` sharper in Laplacian variance (`1454.8` vs `211.4` bilinear). Raw `240x320` KitKat LDPI text row itself has `13.32%` mid-tone anti-aliasing baked in (target for M4.1 bold/pixel-hinted LDPI font).
- [x] **Section B (Dashboard Overhaul & Remove Checkpoints Tab — #2, #3, #4, #12, #13):**
  - Removed stale M1.3 ICS placeholder numbers (`9%`, `126 MB`, `161M/775M`, `39.2 s`) before boot (#2) and cleared telemetry on Stop and slot switch.
  - Removed outdated Dashboard subtitle (#12) and removed `CheckpointsTab` from `NavigationRail` (#13; kept `scripts\checkpoint_avd.ps1` intact on disk).
  - Redesigned CPU Load card (hardware pills in header, removed idle sublabel, Usr/Sys horizontal bars, taller 54px 60s sparkline) and RAM Budget card (header pills + `270 MB cap` + tooltip info icon replacing bottom orange note box, removed orange reserved arc for single centered accent cutoff marker line #3, Active/Cache/Free horizontal bars #4).
- [x] **Section C (SnackBar Auto-Dismiss & Persistent Themes — #5, #14):**
  - Fixed stuck Screenshot SnackBar (#5): `material_ui 1.14.0` defaults `persist = persist ?? action != null`; added `persist: false`, `duration: 3800ms`, and theme-matched floating styling.
  - Added dependency-free atomic `WorkbenchSettingsStore` (`..\artifacts\workbench_settings.json`, outside Git) persisting theme mode, Dark surface tone (`Midnight`/`OLED`/`Slate`), accent hex + saveable/deletable custom swatches, backlight glow toggle/intensity, display rendering mode, UI motion speed, and Reset (#14).
- [x] **Verified gates:** `flutter analyze` (`No issues found!`), `flutter test` (`55/55` passed), `flutter build windows --debug` (succeeded), live `tassve_kk_mod` boot (`52.3s`), `VNC_BANNER=RFB 003.008`, `ORPHAN_EMU=NONE`.

### M4 — Material 3 / One UI Inspired UI Overhaul and Apps (PENDING)

- [ ] **Gate:** `framework-res`, `SystemUI`, and font overlays applied cleanly without breaking `240x320` LDPI layout.
- [ ] **Gate:** Lean zero-dependency API 15 replacement apps (Launcher, Keyboard, Music, Gallery, SMS, Clock, File Manager) install and run within the 270 MB RAM cap.

### M5 — Real GT-S5570I (`tassve`) Packaging and Hardware Validation (PENDING)

- [ ] **Gate:** Flashable package built from CM9 Beta 5.1 MTD base + verified patches; optional standalone Broadcom kernel tuned if needed.
- [ ] **Gate:** Hardware validation checklist passed on real GT-S5570I device (keeping `..\backups\` untouched).

## Baseline Metrics Table (Populated in M1.3)

| Metric | Target / Cap | ICS Baseline (M1.3) | KitKat Baseline (M2.4) | Post-M3 | Notes |
| --- | --- | --- | --- | --- | --- |
| Cold boot time (`sys.boot_completed=1`) | TBD | `39.2 s` | `69.8 s` | **`49.7 s`** (`-2.5s` vs M3.2 `52.2s`) | Post-init cold boot from `launch_emu.ps1` |
| Total / Usable RAM | ~270 MB (real HW) | `341,560 kB` (`333.55 MB`) | `339,048 kB` (`331.10 MB`) | `339,048 kB` (`331.10 MB`) | Emulator `28.0.25` `340 MB` floor |
| Active Used / Free / Cached RAM | TBD | `105.5M` / `142.8M` / `85.3M` | `70.7M` / `151.2M` / `109.2M` | **`74.7M` / `164.3M` / `92.2M`** (`101.3M` PSS) | `195.3 MB` headroom vs `270 MB` cap |
| `/system` Used / Free | Fits MTD partition | `161M` / `775M` (`yaffs2`) | `261.9M` / `541.9M` (`ext4`) | **`190.4M` / `351.5M`** (`-71.5M` / `-27.3%`) | Debloat + ODEX trim + locale pruning |
| `/data` Used / Free | ~180 MB cap | `6M` / `174M` (`yaffs2`) | `13.4M` / `177.0M` (`ext4`) | `44.4M` / `132.6M` (dalvik-cache + mod A) | Matches `disk.dataPartition.size=180M` |
| Dalvik Heap Limit (`dalvik.vm.heapsize`) | TBD | `64m` | `64m` (`low_ram=true`) | `64m` (`5m/32m/64m/0.75/512k/2m`) | CheckJNI `OFF`, StrictMode `0` |
| Idle CPU Load | TBD | `9%` busy (`top`) | `100%` settling at +10s (`top`) | — | Settles after initial media scan |
| VNC Full / Active FPS | Smooth UI | `28.79` / `24.24–28.51 fps` | `28.41` / `32.31 fps` | — | RFB `003.008`, `240x320`, `-gpu off` |
| Baseline Screenshot Path | N/A | `..\artifacts\m1_baseline.png` | `..\artifacts\screenshots\tassve_kk_20261227_043323.png` | — | Both validated `240x320` PNG |

## Key Technical Decisions Log

| Date | Decision | Rationale |
| --- | --- | --- |
| 2026-12-26 | **Route A architecture** | Avoid 20-30 GB CM9/AOSP source tree on a disk-constrained Windows host. Combine pre-built API 15 ARM emulator image + pre-built XDA `broadcomCM` CM9 Beta 5.1 MTD ROM with targeted patching, zero-dependency API 15 Java apps, and static ARMv6 native helpers. |
| 2026-12-26 | **Android Emulator `28.0.25` (QEMU1) required** | Android Emulator `29.0.6+` removed QEMU1, which API 15 goldfish images require. Existing host SDK contains Emulator `36.3.10` (QEMU2 only), so M1.2 must isolate standalone `28.0.25` outside Git. |
| 2026-12-26 | **Strict ARMv6 + VFP binary gate** | BCM21553 does not support ARMv7 or NEON. Any native helper or library must pass instruction verification before packaging. |
| 2026-12-26 | **Strict backup and binary isolation** | `..\backups\` is off-limits to protect stock NAND/EFS (`bml15.img`) and Nandroid dumps. Large artifacts stay outside Git in `..\artifacts\` (or user-approved alternate drive) or gitignored `tools/`. |
| 2026-12-27 | **Direct Google ZIP assembly (bypass `sdkmanager`/JDK 26)** | Downloaded official `emulator-windows-5395263.zip`, `sys-img/android/sysimg_armv7a-15_r02.zip` (note: top-level path returned 404), and `android-15_r05.zip` directly into `..\artifacts\legacy-sdk\`. Copied host ADB `33.0.3` DLLs to keep one ADB version. Verified QEMU1 `-engine classic -gpu off -no-window` boots to Launcher in `42s`. |
| 2026-12-27 | **Disk checkpoints over QEMU1 live snapshots + `fb0` RGB565 spec** | Console `avd snapshot list` returned `KO: No available block device supports snapshots` on QEMU1. Adopted offline SHA256-verified checkpoints (`scripts/checkpoint_avd.ps1`, baseline `m1_clean` `22.28 MB`). Confirmed `/dev/graphics/fb0` is RGB565 `16 bpp`, `stride=480`, `virtual_size=240,640`, `pan=0,320`, `153,600 bytes/frame` (~`105 ms` via `dd`). |
| 2026-12-27 | **M2.1 Flutter `material_ui` & QEMU1 `EV_SYN:0:0` key events** | Flutter `3.50.3` scaffolds Material 3 via `package:material_ui/material_ui.dart`; kept zero extra runtime packages. Live QEMU1 `event codes EV_SYN` defines no string aliases (`EV_SYN:SYN_REPORT:0` fails with `KO:`), so `QemuConsoleClient` sends `EV_KEY:<name>:<0|1> EV_SYN:0:0` for all 6 verified GT-S5570I keys (`0–1 ms` latency). |
| 2026-12-27 | **M2.2 ADB native `framebuffer:` + QEMU1 `BTN_TOUCH` input** | ADB `framebuffer:` returns v1 52-byte RGB565 `240x320` frames at `6.14 fps` (probe) / `4.82–5.49 fps` (Dart client) with no ack byte and no double-buffer tearing, beating `dd` polling cleanly. QEMU1 touch uses `EV_ABS:ABS_X/Y` + `EV_KEY:BTN_TOUCH:1/0` + `EV_SYN:0:0` over serialized TCP `:5554` (`tcpNoDelay`). Screenshots encode directly from live `ui.Image` to PNG in `..\artifacts\screenshots\`. |
| 2026-12-27 | **M2.2b Headless QEMU1 VNC RFB 3.8 + `-gpu off`** | ADB `framebuffer:` topped out at ~5 FPS (`163 ms` guest transport). Benchmarked headless QEMU1 `-qemu -vnc 127.0.0.1:0` (RFB 3.8, `25.85–28.51 fps` active, `0.70 ms` capture + `0.88 ms` decode, zero stray windows) vs off-screen Win32 capture (4+ stray windows/popups, DPI-scaled `192x256`). Kept `-gpu off` because `swiftshader_indirect` and `host` bypassed `goldfish_fb` (`0.0%` non-black on VNC). |
| 2026-12-27 | **M2.3 Single persistent Bourne-shell 1 Hz telemetry + no-`-T` logcat** | Android 4.0.3 `/system/bin/sh` silently skipped `[ $i -eq 0 ]` inside the persistent loop; switching to pure Bourne `case` syntax + `read -r line < /proc/stat` + plain `df` delivered all 4 mounts immediately on tick 1 without per-second `adb` forking. API 15 `logcat` lacks `-T`, so `LogcatService` streams `logcat -v threadtime` with a 3,000-line bounded queue and 50 ms UI coalescing. |
| 2026-12-27 | **M2.4 Multi-ROM slot system + unmodified API 19 KitKat baseline** | Added `slots.json` registry, per-slot checkpoints (`..\artifacts\checkpoints\<avdName>\`), `SlotService` with lock-while-running + clone workflow, and isolated `tassve_kk_base` (`sysimg_armv7a-19_r03.zip`, Android `4.4.4` / API `19`). Kept unmodified `system.img` (`550 MB`), `emulator\`, and `512 MB` `sdcard.img` (`..\artifacts\` = `3.419 GB`). Added `/storage/sdcard` alias to `TelemetryParser.parseAndroidDf` for API 19. |
| 2026-12-27 | **M3.1 KitKat audit findings** | Target base stays KitKat/CM11 (low_ram, 70 MB lower active RAM). system.img is raw ext4 (copy per slot for M3.2). Image is hybrid ODEX: .odex present plus classes.dex in every archive, so baksmali works directly; delete sibling .odex after patching. Remap Left key via qwerty.kl key 139. CheckJNI is on; disable in M3.3. goldfish has no zram or swap, so zram/LZO is queued for the M5 2.6.35.7 kernel. |
| 2026-12-27 | **M3.3 Tier 1 patch suite & CheckJNI/boot-hook findings** | QEMU cmdline sets write-once `ro.kernel.android.checkjni=1`, so `dalvik.vm.checkjni=false` in `build.prop` is the verified runtime override (`CheckJNI is OFF`). KitKat `init.goldfish.sh` (`0550 root:shell`, `goldfish-setup` oneshot) runs at boot under SELinux `Enforcing` and hosts `tassve_tune.sh` with a post-`boot_completed` detached re-apply so `ProcessList` does not leave LMK `minfree` at stock values. Remapping `key 139` to `APP_SWITCH` preserves `input keyevent 82` Keyguard unlock while opening `RecentsActivity`. Added 18 modern root CAs (`156 -> 174`) verified by `CaProbe` `X509TrustManager`. |
| 2026-12-27 | **M3.2 writable `system-qemu.img`, detached launch & toolchain** | QEMU1 `28.0.25` persists `/system` writes only with `<avd>\system-qemu.img` + `-writable-system` (other combinations discard on exit). Launcher uses `Win32_Process.Create` to escape host `JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`. Single-serial ADB policy prevents duplicate `127.0.0.1:5555` while `emulator-5554` is `offline`. On OpenJDK `26.0.1`, `baksmali/smali 3.0.10` and `apktool 2.12.1` pass API 19 round-trips; `apktool 3.0.3` fails linking API 19 `framework-res.apk` attributes. |
| 2026-12-27 | **M3.4b UI layer & essential apps (`SystemUI`, `Launcher2`, `TeleService`, `Settings`, `framework-res`)** | Empirical check proved KitKat accepts modified `/system/priv-app/*.apk` and `framework-res.apk` preserving original `META-INF` + 4-byte-aligned `ZIP_STORED` `resources.arsc` (`sigerr=0`). Used direct binary `resources.arsc` patching on `framework-res.apk` to bypass `aapt2` API 19 `styles.xml:2901` error. Clamped `ImageWallpaper` to `240x320` `RGB_565` (with `goto :cond_104` skipping unscaled offset shift), mapped `DATA_4G`/`DATA_LTE` -> `DATA_3G`, stripped LTE arrays & dead `Printing` header, and tuned Launcher2 (`1x` wallpaper, native `120 dpi` icons, no HW layer cache). Idle Total PSS dropped below 100 MB (`99.13 MB`). |