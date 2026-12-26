import 'dart:io';
import 'dart:ui' as ui;

/// Encodes the active live [ui.Image] directly to PNG with zero external
/// dependencies and zero guest `/sdcard` roundtrip.
class ScreenshotService {
  const ScreenshotService._();

  /// Builds `tassve_YYYYMMDD_HHMMSS.png` for the given [timestamp].
  static String buildFilename(DateTime timestamp) {
    final y = timestamp.year.toString().padLeft(4, '0');
    final mo = timestamp.month.toString().padLeft(2, '0');
    final d = timestamp.day.toString().padLeft(2, '0');
    final h = timestamp.hour.toString().padLeft(2, '0');
    final mi = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    return 'tassve_$y$mo${d}_$h$mi$s.png';
  }

  /// Encodes [image] to PNG and writes it to [screenshotsDir].
  static Future<File> saveImageAsPng({
    required ui.Image image,
    required String screenshotsDir,
    DateTime? timestamp,
  }) async {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      throw StateError('Failed to encode live frame to PNG.');
    }

    final dir = Directory(screenshotsDir);
    await dir.create(recursive: true);

    final baseName = buildFilename(timestamp ?? DateTime.now());
    final sep = Platform.pathSeparator;
    var candidate = File('${dir.path}$sep$baseName');
    if (await candidate.exists()) {
      final stem = baseName.substring(0, baseName.length - 4);
      var suffix = 1;
      while (await candidate.exists()) {
        candidate = File('${dir.path}$sep${stem}_$suffix.png');
        suffix++;
      }
    }

    final bytes = byteData.buffer.asUint8List(
      byteData.offsetInBytes,
      byteData.lengthInBytes,
    );
    await candidate.writeAsBytes(bytes, flush: true);
    return candidate;
  }

  /// Opens [dirPath] in Windows Explorer (creates it first if absent).
  static Future<void> openFolderInExplorer(String dirPath) async {
    final dir = Directory(dirPath);
    await dir.create(recursive: true);
    await Process.start(
      'explorer.exe',
      <String>[dir.path],
      runInShell: false,
    );
  }
}
