import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Resolves internal app metadata files under Application Support.
class AppDataDirectory {
  AppDataDirectory._();

  @visibleForTesting
  static Directory? debugSupportDirOverride;

  static Future<File> resolveFile(
    String fileName, {
    Directory? supportDirOverride,
  }) async {
    final targetDir =
        supportDirOverride ??
        debugSupportDirOverride ??
        await getApplicationSupportDirectory();
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }
    return File(p.join(targetDir.path, fileName));
  }
}
