# Emulator UI Workbench (M2 Placeholder)

This directory will house the Material 3 desktop emulator workbench introduced in **Milestone M2**.

## Planned Capabilities

- Live framebuffer screen view matching the GT-S5570I display (`240x320` @ `120 dpi`, LDPI).
- Virtual hardware buttons (Home, Menu, Back, Search, Power, Volume Up/Down).
- Live telemetry panels (RAM, CPU, `/system` and `/data` storage).
- Integrated `logcat` viewer with filtering.
- Fast emulator snapshot save/restore controls.

## Host Tooling Note

Flutter `3.50.3` (stable) and Python `3.13.5` are already installed on the Windows host and available for M2 implementation. See [HANDOFF.md](../HANDOFF.md) for exact paths and versions.
