import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tassve_workbench/services/workspace_path_resolver.dart';

void main() {
  late Directory tmp;
  final sep = Platform.pathSeparator;

  setUp(() => tmp = Directory.systemTemp.createTempSync('tassve_resolver_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Directory makeRoot(String path) {
    final root = Directory(path)..createSync(recursive: true);
    Directory('${root.path}${sep}scripts').createSync();
    for (final s in ['launch_emu', 'stop_emu', 'checkpoint_avd']) {
      File('${root.path}${sep}scripts$sep$s.ps1').writeAsStringSync('');
    }
    return root;
  }

  test('dev checkout: artifacts is a sibling of the repo', () {
    final root = makeRoot('${tmp.path}${sep}tassve-emulator');
    Directory('${tmp.path}${sep}artifacts').createSync();
    final p = WorkspacePathResolver.resolve(startDirectory: root.path);
    expect(p.repoRoot, root.path);
    expect(p.artifactsDir, '${tmp.path}${sep}artifacts');
  });

  test('portable release inside artifacts\\releases uses that artifacts dir', () {
    final root = makeRoot(
      '${tmp.path}${sep}artifacts${sep}releases${sep}tassve-emulator-v1.0.0-win64',
    );
    final p = WorkspacePathResolver.resolve(startDirectory: root.path);
    expect(p.repoRoot, root.path);
    expect(p.artifactsDir, '${tmp.path}${sep}artifacts');
  });

  test('portable folder with artifacts next to it', () {
    final root = makeRoot('${tmp.path}${sep}app');
    Directory('${root.path}${sep}artifacts').createSync();
    final p = WorkspacePathResolver.resolve(startDirectory: root.path);
    expect(p.artifactsDir, '${root.path}${sep}artifacts');
  });
}
