import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;

/// Shared native channel bridge and desktop capability helpers.
class PlatformBridge {
  PlatformBridge._();

  static const MethodChannel desktopChannel = MethodChannel('com.yin.pdfreor/desktop');

  static Future<bool> openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return false;
    }
    try {
      final ok = await desktopChannel.invokeMethod<bool>('openUrl', {'url': url});
      if (ok == true) return true;
    } on MissingPluginException {
      // Fall through to OS command fallback when native channel is unattached.
    } catch (_) {
      if (!Platform.isLinux && !Platform.isWindows) return false;
    }
    if (Platform.isLinux) {
      try {
        final result = await Process.run('xdg-open', [url]);
        return result.exitCode == 0;
      } catch (_) {
        return false;
      }
    }
    if (Platform.isWindows) {
      try {
        final result = await Process.run('rundll32', ['url.dll,FileProtocolHandler', url]);
        return result.exitCode == 0;
      } catch (_) {
        return false;
      }
    }
    return false;
  }

  static Future<OpenResult> openFileExternally(String filePath) async {
    if (Platform.isMacOS) {
      try {
        final opened = await desktopChannel.invokeMethod<bool>(
          'openFile',
          {'path': filePath},
        );
        return OpenResult(
          type: opened == true ? ResultType.done : ResultType.error,
          message: opened == true ? 'done' : 'Unable to open file in external app',
        );
      } on MissingPluginException {
        // Fall through to OpenFilex if native handler is unavailable (e.g. tests).
      } catch (e) {
        return OpenResult(type: ResultType.error, message: e.toString());
      }
    }
    return OpenFilex.open(filePath);
  }

  static String get revealInFolderLabel =>
      Platform.isMacOS ? 'Show in Finder' : 'Show in Folder';

  static Future<bool> revealFileInFolder(String filePath) async {
    if (filePath.isEmpty) return false;
    try {
      final ok = await desktopChannel.invokeMethod<bool>(
        'revealInFolder',
        {'path': filePath},
      );
      if (ok != null) return ok;
    } on MissingPluginException {
      // Fall through to OS process fallback when native handler is unattached.
    } catch (_) {
      if (!Platform.isLinux && !Platform.isMacOS && !Platform.isWindows) {
        return false;
      }
    }

    if (!await File(filePath).exists() && !await Directory(filePath).exists()) {
      return false;
    }

    if (Platform.isMacOS) {
      try {
        final res = await Process.run('open', ['-R', filePath]);
        return res.exitCode == 0;
      } catch (_) {
        return false;
      }
    }

    if (Platform.isWindows) {
      try {
        final normalized = p.windows.normalize(filePath);
        await Process.run('explorer.exe', ['/select,$normalized']);
        return true;
      } catch (_) {
        return false;
      }
    }

    if (Platform.isLinux) {
      try {
        final fileUri = Uri.file(filePath).toString();
        final dbusRes = await Process.run('dbus-send', [
          '--session',
          '--print-reply',
          '--dest=org.freedesktop.FileManager1',
          '--type=method_call',
          '/org/freedesktop/FileManager1',
          'org.freedesktop.FileManager1.ShowItems',
          'array:string:$fileUri',
          'string:',
        ]);
        if (dbusRes.exitCode == 0) return true;
      } catch (_) {}
      try {
        final parentDir = File(filePath).parent.path;
        final xdgRes = await Process.run('xdg-open', [parentDir]);
        return xdgRes.exitCode == 0;
      } catch (_) {
        return false;
      }
    }

    return false;
  }

  static Future<Uint8List?> getClipboardImage() async {
    try {
      final bytes = await desktopChannel.invokeMethod<Uint8List>('getClipboardImage');
      if (bytes != null && bytes.isNotEmpty) {
        if (bytes.length > 2 && bytes[0] == 0x42 && bytes[1] == 0x4D) {
          return await _transcodeBmpToPng(bytes) ?? bytes;
        }
        return bytes;
      }
    } catch (_) {}
    return null;
  }

  static Future<Uint8List?> _transcodeBmpToPng(Uint8List bmpBytes) async {
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(bmpBytes);
      final frame = await codec.getNextFrame();
      image = frame.image;
      final pngData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (pngData != null && pngData.lengthInBytes > 0) {
        return pngData.buffer.asUint8List(
          pngData.offsetInBytes,
          pngData.lengthInBytes,
        );
      }
    } catch (_) {
      // Return null so caller falls back to original BMP bytes.
    } finally {
      image?.dispose();
      codec?.dispose();
    }
    return null;
  }
}
