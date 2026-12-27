import 'dart:io';

/// Resolved absolute paths inside the tassve-emulator workspace.
class WorkspacePaths {
  const WorkspacePaths({
    required this.repoRoot,
    required this.artifactsDir,
    required this.launchScriptPath,
    required this.stopScriptPath,
    required this.checkpointScriptPath,
    required this.adbExecutablePath,
    required this.emuBootLogPath,
    required this.screenshotsDir,
    required this.checkpointsDir,
    required this.logsDir,
    required this.avdDir,
    required this.slotsRegistryPath,
    required this.settingsPath,
  });

  final String repoRoot;
  final String artifactsDir;
  final String launchScriptPath;
  final String stopScriptPath;
  final String checkpointScriptPath;
  final String adbExecutablePath;
  final String emuBootLogPath;
  final String screenshotsDir;
  final String checkpointsDir;
  final String logsDir;
  final String avdDir;
  final String slotsRegistryPath;
  final String settingsPath;
}

/// Locates the tassve-emulator root (a repo checkout, or a portable release folder
/// with `scripts\` next to the `.exe`) and the shared `artifacts\` directory
/// (searched in the root and every ancestor; the root itself may live inside it).
class WorkspacePathResolver {
  const WorkspacePathResolver._();

  static const _requiredScripts = <String>[
    'launch_emu.ps1',
    'stop_emu.ps1',
    'checkpoint_avd.ps1',
  ];

  static WorkspacePaths resolve({
    String? startDirectory,
    String? executablePath,
  }) {
    final candidates = <String>[
      if (startDirectory != null && startDirectory.trim().isNotEmpty)
        startDirectory,
      Directory.current.path,
      File(executablePath ?? Platform.resolvedExecutable).parent.path,
    ];

    for (final candidate in candidates) {
      final repoRoot = _walkUpForRepoRoot(Directory(candidate));
      if (repoRoot != null) {
        return _buildPaths(repoRoot);
      }
    }

    throw StateError(
      'Unable to locate tassve-emulator root (expected '
      'scripts\\launch_emu.ps1, scripts\\stop_emu.ps1, and '
      'scripts\\checkpoint_avd.ps1).',
    );
  }

  static Directory? _walkUpForRepoRoot(Directory start) {
    var current = start.absolute;
    while (true) {
      if (_hasRequiredScripts(current.path)) {
        return current;
      }
      final parent = current.parent;
      if (parent.path == current.path) {
        return null;
      }
      current = parent;
    }
  }

  static bool _hasRequiredScripts(String rootPath) {
    for (final script in _requiredScripts) {
      final file = File(_join(rootPath, 'scripts', script));
      if (!file.existsSync()) {
        return false;
      }
    }
    return true;
  }

  static WorkspacePaths _buildPaths(Directory repoRoot) {
    final rootPath = repoRoot.path;
    final artifactsDir = _findArtifactsDir(repoRoot);
    final isolatedAdb = _join(
      artifactsDir,
      'legacy-sdk',
      'platform-tools',
      'adb.exe',
    );
    final adbExecutablePath = File(isolatedAdb).existsSync()
        ? isolatedAdb
        : 'adb';

    return WorkspacePaths(
      repoRoot: rootPath,
      artifactsDir: artifactsDir,
      launchScriptPath: _join(rootPath, 'scripts', 'launch_emu.ps1'),
      stopScriptPath: _join(rootPath, 'scripts', 'stop_emu.ps1'),
      checkpointScriptPath: _join(rootPath, 'scripts', 'checkpoint_avd.ps1'),
      adbExecutablePath: adbExecutablePath,
      emuBootLogPath: _join(artifactsDir, 'emu_boot.log'),
      screenshotsDir: _join(artifactsDir, 'screenshots'),
      checkpointsDir: _join(artifactsDir, 'checkpoints'),
      logsDir: _join(artifactsDir, 'logs'),
      avdDir: _join(artifactsDir, 'avd'),
      slotsRegistryPath: _join(artifactsDir, 'avd', 'slots.json'),
      settingsPath: _join(artifactsDir, 'workbench_settings.json'),
    );
  }

  static String _findArtifactsDir(Directory root) {
    var current = root.absolute;
    while (true) {
      final name = current.uri.pathSegments.lastWhere(
        (s) => s.isNotEmpty,
        orElse: () => '',
      );
      if (name.toLowerCase() == 'artifacts') {
        return current.path;
      }
      final candidate = Directory(_join(current.path, 'artifacts'));
      if (candidate.existsSync()) {
        return candidate.path;
      }
      final parent = current.parent;
      if (parent.path == current.path) {
        return _join(root.parent.path, 'artifacts');
      }
      current = parent;
    }
  }

  static String _join(String a, String b, [String? c, String? d]) {
    final sep = Platform.pathSeparator;
    final parts = <String>[a, b, ?c, ?d];
    return parts
        .map((part) {
          var s = part;
          while (s.length > 1 && (s.endsWith('/') || s.endsWith('\\'))) {
            s = s.substring(0, s.length - 1);
          }
          return s;
        })
        .join(sep);
  }
}
