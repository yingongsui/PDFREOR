import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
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

  static Future<({bool ok, String message})> openFileExternally(String filePath) async {
    if (filePath.isEmpty) {
      return (ok: false, message: 'Empty file path');
    }
    try {
      final opened = await desktopChannel.invokeMethod<bool>(
        'openFile',
        {'path': filePath},
      );
      if (opened != null) {
        return (
          ok: opened,
          message: opened ? 'done' : 'Unable to open file in external app',
        );
      }
    } on MissingPluginException {
      // Fall through to OS command fallback when native channel is unattached.
    } catch (e) {
      return (ok: false, message: e.toString());
    }

    if (!await File(filePath).exists()) {
      return (ok: false, message: 'File does not exist');
    }

    try {
      final ProcessResult res;
      if (Platform.isMacOS) {
        res = await Process.run('open', [filePath]);
      } else if (Platform.isLinux) {
        res = await Process.run('xdg-open', [filePath]);
      } else if (Platform.isWindows) {
        res = await Process.run('cmd', ['/c', 'start', '', filePath]);
      } else {
        return (ok: false, message: 'Unsupported platform');
      }
      final ok = res.exitCode == 0;
      return (
        ok: ok,
        message: ok ? 'done' : (res.stderr.toString().trim()),
      );
    } catch (e) {
      return (ok: false, message: e.toString());
    }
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
