# ROM Overlays and Patches (M3 / M4 Placeholder)

This directory will hold ROM overlays, `apktool`/`jadx`/smali patches, resource overrides, and configuration assets introduced in **Milestones M3 and M4**.

## Planned Scope

- **M3 (Under-the-hood optimization):** Debloat lists, LowMemoryKiller and Dalvik VM tuning, updated root CA certificates, static ARMv6 TLS 1.3 local proxy configuration, `/sd-ext` offloading scripts, and the ARMv6 instruction verification gate.
- **M4 (UI overhaul & apps):** Material 3 / One UI inspired `framework-res` and `SystemUI` overlays, fonts, and lean zero-dependency API 15 replacement system apps (Launcher, Keyboard, Music, Gallery, SMS, Clock, File Manager).

## Hard Architecture Constraint

All native binaries, shared libraries, and helper tools targeting GT-S5570I (`tassve`) **must** be compiled for **ARMv6 + VFP** only:

- **NO ARMv7** instructions
- **NO NEON** instructions

Do **not** commit compiled `.apk`, `.jar`, `.so`, `.img`, `.zip`, or other large binaries here. See [.gitignore](../.gitignore) and [PROJECT_STATUS.md](../PROJECT_STATUS.md).
