# Handoff - TassVE Emulator

The emulator workbench is **COMPLETE (v1.1.0)**. See [PROJECT_STATUS.md](PROJECT_STATUS.md).

ROM work (Milestone 4.1 next) continues only in [tassve-rom](https://github.com/Un920/tassve-rom). The ROM repo's scripts call `scripts\launch_emu.ps1` and `scripts\stop_emu.ps1` from this repo, so keep their parameters stable.

## Workspace

- Repo: `C:\Users\Un9\Desktop\GT-S5570I\tassve-workbench` (local folder name kept; remote `https://github.com/Un920/tassve-emulator.git`, branch `main`)
- Sibling folders: `..\artifacts\` (not in Git), `..\tassve-rom\`

## Safety Rules

- Never touch `..\backups\`, `..\artifacts\avd\`, `legacy-sdk\`, `checkpoints\`, `tools\`, `downloads\`, or the host `Android\Sdk`.
- Never print or commit `%USERPROFILE%\.emulator_console_auth_token`.
- Never commit build outputs, binaries, APKs, JARs, images, screenshots, `workbench_settings.json`, or release ZIPs.

## Path Resolution

`WorkspacePathResolver` finds the root (folder containing `scripts\launch_emu.ps1`, `stop_emu.ps1`, `checkpoint_avd.ps1`) by walking up from the working directory or the `.exe`. `artifacts\` is the first `artifacts` folder found in the root or any ancestor. The scripts use the same rule.

## Commands

From `emulator-ui\`: `flutter analyze`, `flutter test`, `flutter run -d windows`, `flutter build windows --release`.