import 'dart:io';
import 'package:path/path.dart' as p;

class PdfFileInfo {
  final String path;
  final String name;
  final int sizeInBytes;
  final DateTime lastModified;

  PdfFileInfo({
    required this.path,
    required this.name,
    required this.sizeInBytes,
    required this.lastModified,
  });

  factory PdfFileInfo.fromFile(File file) {
    int size = 0;
    DateTime modified = DateTime.now();
    try {
      final stat = file.statSync();
      size = stat.size;
      modified = stat.modified;
    } catch (_) {}

    final base = p.basename(file.path);
    final name = base.isNotEmpty ? base : 'document.pdf';
    return PdfFileInfo(
      path: file.path,
      name: name,
      sizeInBytes: size,
      lastModified: modified,
    );
  }

  String get formattedSize {
    if (sizeInBytes < 1024) {
      return '$sizeInBytes B';
    } else if (sizeInBytes < 1024 * 1024) {
      return '${(sizeInBytes / 1024).toStringAsFixed(1)} KB';
    } else if (sizeInBytes < 1024 * 1024 * 1024) {
      return '${(sizeInBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    } else {
      return '${(sizeInBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
  }

  String get parentDirectoryName => p.basename(p.dirname(path));

  String get parentDirectoryPath => p.dirname(path);

  static String _twoDigits(int n) => n >= 10 ? '$n' : '0$n';

  /// Formats [lastModified] as `yyyy-MM-dd`.
  String get formattedDate {
    final d = lastModified;
    return '${d.year.toString().padLeft(4, '0')}-${_twoDigits(d.month)}-${_twoDigits(d.day)}';
  }

  /// Formats [lastModified] as `yyyy-MM-dd HH:mm`.
  String get formattedDateTimeShort {
    final d = lastModified;
    return '$formattedDate ${_twoDigits(d.hour)}:${_twoDigits(d.minute)}';
  }

  /// Formats [lastModified] as `yyyy-MM-dd HH:mm:ss`.
  String get formattedDateTimeFull {
    final d = lastModified;
    return '$formattedDateTimeShort:${_twoDigits(d.second)}';
  }

  bool hasSameMetadata(PdfFileInfo other) =>
      path == other.path &&
      name == other.name &&
      sizeInBytes == other.sizeInBytes &&
      lastModified.millisecondsSinceEpoch ==
          other.lastModified.millisecondsSinceEpoch;

  Map<String, dynamic> toJson() => {
        'p': path,
        'n': name,
        's': sizeInBytes,
        'm': lastModified.millisecondsSinceEpoch,
      };

  static PdfFileInfo? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final path = (raw['p'] ?? raw['path']) as String?;
    if (path == null || path.isEmpty) return null;
    final nameRaw = (raw['n'] ?? raw['name']) as String?;
    final resolvedName = (nameRaw != null && nameRaw.isNotEmpty)
        ? nameRaw
        : p.basename(path);
    final size = ((raw['s'] ?? raw['sizeInBytes']) as num?)?.toInt() ?? 0;
    final modifiedMs = ((raw['m'] ?? raw['lastModified']) as num?)?.toInt() ?? 0;
    return PdfFileInfo(
      path: path,
      name: resolvedName.isNotEmpty ? resolvedName : 'document.pdf',
      sizeInBytes: size < 0 ? 0 : size,
      lastModified: DateTime.fromMillisecondsSinceEpoch(modifiedMs),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PdfFileInfo &&
          runtimeType == other.runtimeType &&
          path == other.path;

  @override
  int get hashCode => path.hashCode;
}

