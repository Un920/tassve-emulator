# Project Status — TassVE Modern

Last updated: 2026-12-27 (M1.2 complete)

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
- **Host disk status:** Space freed on `C:\` (**11.79 GB free** after M1.2 setup). Isolated artifacts live in `..\artifacts\` (**1.537 GB / 1,574.17 MB** total, under the 2.5 GB Route A budget).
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

### M1.3 — Baseline Telemetry Capture (PENDING)

- [ ] **Gate:** Cold boot time, RAM, `/system` and `/data` usage, Dalvik heap limit, idle CPU, and framebuffer screenshot captured from the unmodified baseline AVD.
- [ ] **Gate:** Baseline Metrics table below is fully populated and verified.

### M2 — Material 3 Desktop Emulator Workbench (PENDING)

- [ ] **Gate:** Workbench in `emulator-ui/` renders live `240x320` framebuffer, sends virtual hardware button events, displays live RAM/CPU/storage stats, streams `logcat`, and manages fast snapshots.

### M3 — Under-the-Hood Optimization (PENDING)

- [ ] **Gate:** Debloat list, LowMemoryKiller/Dalvik tuning, updated CA certificates, static ARMv6 TLS 1.3 local proxy, and `/sd-ext` offloading implemented and tested on emulator.
- [ ] **Gate:** Automated ARMv6 instruction verification gate passes with zero ARMv7 or NEON instructions in any native binary/library.

### M4 — Material 3 / One UI Inspired UI Overhaul and Apps (PENDING)

- [ ] **Gate:** `framework-res`, `SystemUI`, and font overlays applied cleanly without breaking `240x320` LDPI layout.
- [ ] **Gate:** Lean zero-dependency API 15 replacement apps (Launcher, Keyboard, Music, Gallery, SMS, Clock, File Manager) install and run within the 270 MB RAM cap.

### M5 — Real GT-S5570I (`tassve`) Packaging and Hardware Validation (PENDING)

- [ ] **Gate:** Flashable package built from CM9 Beta 5.1 MTD base + verified patches; optional standalone Broadcom kernel tuned if needed.
- [ ] **Gate:** Hardware validation checklist passed on real GT-S5570I device (keeping `..\backups\` untouched).

## Baseline Metrics Table (To Be Filled in M1.3)

| Metric | Target / Cap | Baseline (M1.3) | Post-M3 | Notes |
| --- | --- | --- | --- | --- |
| Cold boot time (`sys.boot_completed=1`) | TBD | — | — | — |
| Total / Usable RAM | ~270 MB | — | — | — |
| Idle Used / Free RAM | TBD | — | — | — |
| `/system` Used / Free | Fits MTD partition | — | — | — |
| `/data` Used / Free | ~180 MB cap | — | — | — |
| Dalvik Heap Limit (`dalvik.vm.heapsize`) | TBD | — | — | — |
| Idle CPU Load | TBD | — | — | — |
| Emulator Engine / Version | `28.0.25` (QEMU1) | — | — | — |
| Baseline Screenshot Path | N/A | — | — | — |

## Key Technical Decisions Log

| Date | Decision | Rationale |
| --- | --- | --- |
| 2026-12-26 | **Route A architecture** | Avoid 20-30 GB CM9/AOSP source tree on a disk-constrained Windows host. Combine pre-built API 15 ARM emulator image + pre-built XDA `broadcomCM` CM9 Beta 5.1 MTD ROM with targeted patching, zero-dependency API 15 Java apps, and static ARMv6 native helpers. |
| 2026-12-26 | **Android Emulator `28.0.25` (QEMU1) required** | Android Emulator `29.0.6+` removed QEMU1, which API 15 goldfish images require. Existing host SDK contains Emulator `36.3.10` (QEMU2 only), so M1.2 must isolate standalone `28.0.25` outside Git. |
| 2026-12-26 | **Strict ARMv6 + VFP binary gate** | BCM21553 does not support ARMv7 or NEON. Any native helper or library must pass instruction verification before packaging. |
| 2026-12-26 | **Strict backup and binary isolation** | `..\backups\` is off-limits to protect stock NAND/EFS (`bml15.img`) and Nandroid dumps. Large artifacts stay outside Git in `..\artifacts\` (or user-approved alternate drive) or gitignored `tools/`. |
| 2026-12-27 | **Direct Google ZIP assembly (bypass `sdkmanager`/JDK 26)** | Downloaded official `emulator-windows-5395263.zip`, `sys-img/android/sysimg_armv7a-15_r02.zip` (note: top-level path returned 404), and `android-15_r05.zip` directly into `..\artifacts\legacy-sdk\`. Copied host ADB `33.0.3` DLLs to keep one ADB version. Verified QEMU1 `-engine classic -gpu off -no-window` boots to Launcher in `42s`. |
