# Project TassVE Modern

A modernized, heavily optimized Android 4.0.4 (CyanogenMod 9) ROM experience for the **Samsung Galaxy Mini Plus (GT-S5570I)**, codename `tassve`, developed and tested on a constrained emulator before flashing real hardware.

## Route A Architecture (Mandatory)

This project explicitly avoids downloading or compiling the 20-30 GB CM9/AOSP source tree:

- **Disk budget:** Total project disk usage must stay strictly under **2.5 GB**.
- **Emulator baseline:** Pre-built Android 4.0.3 (API 15) ARM EABI goldfish emulator image running on **Android Emulator 28.0.25 (QEMU1)**. Emulator `29.0.6+` removed QEMU1 and cannot boot API 15 goldfish images.
- **ROM baseline:** Pre-built XDA `broadcomCM` CM9 Beta 5.1 MTD ROM for GT-S5570I.
- **Customization workflow:** On-demand upstream GitHub file inspection, `apktool`/`jadx`/smali patching, custom zero-dependency API 15 Java apps, static ARMv6+VFP native helpers, and (if needed in M5) a standalone Broadcom kernel build.

## Target Hardware Constraints (Never Violate)

- **SoC / CPU:** Broadcom BCM21553, ARMv6 + VFP @ 832 MHz (**NO ARMv7, NO NEON**)
- **RAM:** ~270 MB usable RAM cap
- **Storage:** 512 MB NAND (~180 MB `/data`)
- **Display:** `240x320` @ `120 dpi` (LDPI)
- **OS / API:** Android 4.0.4 / API 15

## Hard Safety Rules

- `../backups/` holds irreplaceable stock NAND/EFS dumps (`bml15.img`) and Nandroid backups. It is **strictly off-limits** — never read, list, modify, move, delete, or copy anything from it into this repo.
- Large binaries, emulator images, SDK downloads, and ROM zips must remain outside Git (in `../artifacts/` or gitignored local tool folders).

## Repository Layout

- `scripts/` — Automation, telemetry, patching, and verification scripts (starting M1.2+).
- `docs/` — Supporting technical documentation and captured reports.
- `tools/` — Placeholder directory for local CLI helpers (downloaded binaries are gitignored; scripts and `.gitkeep` are tracked).
- `emulator-ui/` — Material 3 desktop emulator workbench (Milestone M2).
- `patches/` — ROM overlays, smali/resource patches, and app/proxy configs (Milestones M3-M4).
- `PROJECT_STATUS.md` — Specs, disk budget, milestone pass/fail gates, baseline metrics table, and technical decisions log.
- `HANDOFF.md` — 30-second cold-start guide for agents, including host audit results and the next atomic step.

## 5-Milestone Roadmap

| Milestone | Summary | Status |
| --- | --- | --- |
| **M1.1** | Repo scaffolding, continuity docs, and host environment audit | Complete |
| **M1.2** | Minimal API 15 SDK + Emulator 28.0.25 (QEMU1) setup + headless `240x320` / 270 MB boot | Pending |
| **M1.3** | Baseline telemetry capture (boot time, RAM, storage, screenshot) and verification | Pending |
| **M2** | Material 3 desktop emulator workbench (framebuffer, buttons, stats, logcat, snapshots) | Pending |
| **M3** | Under-the-hood optimization (debloat, LMK/Dalvik, CA certs, TLS 1.3 proxy, `/sd-ext`, ARMv6 gate) | Pending |
| **M4** | Material 3 / One UI inspired UI overhaul + lean API 15 replacement system apps | Pending |
| **M5** | Real GT-S5570I (`tassve`) packaging, Broadcom kernel tuning, and hardware validation | Pending |
