import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfreor/services/platform_bridge.dart';

Uint8List _buildMinimal24BitBmp() {
  // 1x1 24-bit uncompressed BMP (14-byte BITMAPFILEHEADER + 40-byte BITMAPINFOHEADER + 4-byte padded row)
  final bytes = ByteData(58);
  // 'BM'
  bytes.setUint8(0, 0x42);
  bytes.setUint8(1, 0x4D);
  bytes.setUint32(2, 58, Endian.little);
  bytes.setUint32(10, 54, Endian.little);
  // BITMAPINFOHEADER
  bytes.setUint32(14, 40, Endian.little);
  bytes.setInt32(18, 1, Endian.little);
  bytes.setInt32(22, 1, Endian.little);
  bytes.setUint16(26, 1, Endian.little);
  bytes.setUint16(28, 24, Endian.little);
  bytes.setUint32(34, 4, Endian.little);
  // Pixel BGR (blue=255, green=0, red=0)
  bytes.setUint8(54, 0xFF);
  bytes.setUint8(55, 0x00);
  bytes.setUint8(56, 0x00);
  return bytes.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.desktopChannel, null);
  });

  test('PlatformBridge.getClipboardImage transcodes Win32 BMP payloads to PNG', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.desktopChannel, (call) async {
      if (call.method == 'getClipboardImage') {
        return _buildMinimal24BitBmp();
      }
      return null;
    });

    final result = await PlatformBridge.getClipboardImage();
    expect(result, isNotNull);
    expect(result!.length, greaterThan(8));
    // PNG magic signature: 89 50 4E 47
    expect(result.sublist(0, 4), equals([0x89, 0x50, 0x4E, 0x47]));
  });

  test('PlatformBridge.openUrl rejects non-http schemes and forwards valid URLs', () async {
    String? openedUrl;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.desktopChannel, (call) async {
      if (call.method == 'openUrl') {
        openedUrl = (call.arguments as Map)['url'] as String?;
        return true;
      }
      return null;
    });

    expect(await PlatformBridge.openUrl('file:///etc/passwd'), isFalse);
    expect(openedUrl, isNull);

    expect(await PlatformBridge.openUrl('https://github.com/yingongsui/PDFREOR'), isTrue);
    expect(openedUrl, 'https://github.com/yingongsui/PDFREOR');
  });

  test('PlatformBridge.revealFileInFolder forwards valid paths via native channel', () async {
    String? revealedPath;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.desktopChannel, (call) async {
      if (call.method == 'revealInFolder') {
        revealedPath = (call.arguments as Map)['path'] as String?;
        return true;
      }
      return null;
    });

    expect(await PlatformBridge.revealFileInFolder(''), isFalse);
    expect(revealedPath, isNull);

    expect(
      await PlatformBridge.revealFileInFolder('/Users/yin/Documents/sample.pdf'),
      isTrue,
    );
    expect(revealedPath, '/Users/yin/Documents/sample.pdf');
  });

  test('PlatformBridge.openFileExternally forwards valid paths via native channel', () async {
    String? openedPath;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(PlatformBridge.desktopChannel, (call) async {
      if (call.method == 'openFile') {
        openedPath = (call.arguments as Map)['path'] as String?;
        return true;
      }
      return null;
    });

    final emptyRes = await PlatformBridge.openFileExternally('');
    expect(emptyRes.ok, isFalse);
    expect(openedPath, isNull);

    final validRes = await PlatformBridge.openFileExternally('/Users/yin/Documents/paper.pdf');
    expect(validRes.ok, isTrue);
    expect(openedPath, '/Users/yin/Documents/paper.pdf');
  });
}
