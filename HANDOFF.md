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
- **Workspace drive (`C:\`):** **11.79 GB free** after M1.2 setup (user freed space; total `..\artifacts\` usage is **1,574.17 MB / 1.537 GB**, under the `2.5 GB` budget).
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

## 5. Exact Next Atomic Step (M1.3)

1. Run `.\scripts\launch_emu.ps1`, attach via `adb connect 127.0.0.1:5555` if `emulator-5554` is not auto-listed, and capture unmodified baseline telemetry (cold boot time, RAM, `/system` and `/data` usage, `dalvik.vm.heapsize`, idle CPU, and `/mnt/sdcard` mount state).
2. Capture a clean baseline framebuffer screenshot (`240x320`) and save a clean baseline AVD snapshot before any M3 modifications.
3. Populate the Baseline Metrics table in `PROJECT_STATUS.md` and update `HANDOFF.md`.
