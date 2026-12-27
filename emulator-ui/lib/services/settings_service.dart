import 'dart:convert';
import 'dart:io';

/// Dependency-free atomic JSON settings store saved outside Git
/// (`..\artifacts\workbench_settings.json`).
class WorkbenchSettingsStore {
  const WorkbenchSettingsStore(this.filePath);

  final String filePath;

  Map<String, dynamic> loadSync() {
    final file = File(filePath);
    if (!file.existsSync()) {
      return <String, dynamic>{};
    }
    try {
      final decoded = jsonDecode(file.readAsStringSync(encoding: utf8));
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v));
      }
    } catch (_) {
      // Corrupt or unreadable settings fall back cleanly to defaults.
    }
    return <String, dynamic>{};
  }

  void saveSync(Map<String, dynamic> data) {
    try {
      final target = File(filePath);
      target.parent.createSync(recursive: true);
      final encoded = const JsonEncoder.withIndent('  ').convert(data);
      final tmp = File('${target.path}.tmp');
      tmp.writeAsStringSync('$encoded\n', encoding: utf8, flush: true);
      try {
        tmp.renameSync(target.path);
      } catch (_) {
        tmp.copySync(target.path);
        if (tmp.existsSync()) {
          tmp.deleteSync();
        }
      }
    } catch (_) {
      // Ignore write failures on read-only paths so UI stays responsive.
    }
  }
}
