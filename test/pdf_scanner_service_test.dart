import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pdfreor/models/pdf_file_info.dart';
import 'package:pdfreor/services/app_data_directory.dart';
import 'package:pdfreor/services/pdf_scanner_service.dart';
import 'package:pdfreor/services/pdf_thumbnail_service.dart';

void main() {
  tearDown(() {
    AppDataDirectory.debugSupportDirOverride = null;
    PdfScannerService.instance.resetForTesting();
  });

  test('PdfScannerService.directoryUriToPath normalizes directory URIs cleanly', () {
    expect(PdfScannerService.directoryUriToPath(null), isNull);
    expect(
      PdfScannerService.directoryUriToPath(Uri.parse('content://tree/primary:Docs')),
      isNull,
    );
    expect(
      PdfScannerService.directoryUriToPath(
        Uri.directory('/Users/yin/Desktop/My Papers/', windows: false),
        isWindows: false,
      ),
      '/Users/yin/Desktop/My Papers',
    );
    expect(
      PdfScannerService.directoryUriToPath(
        Uri.directory('/', windows: false),
        isWindows: false,
      ),
      '/',
    );
    expect(
      PdfScannerService.directoryUriToPath(
        Uri.directory(r'C:\Users\yin\Docs\', windows: true),
        isWindows: true,
      ),
      r'C:\Users\yin\Docs',
    );
    expect(
      PdfScannerService.directoryUriToPath(
        Uri.directory(r'C:\', windows: true),
        isWindows: true,
      ),
      r'C:\',
    );
  });

  test('PdfScannerService persists cached scan metadata and restores initial snapshot', () async {
    final tempDir = Directory.systemTemp.createTempSync('pdfreor_lib_cache_');
    addTearDown(() => tempDir.deleteSync(recursive: true));
    AppDataDirectory.debugSupportDirOverride = tempDir;
    PdfScannerService.instance.resetForTesting();

    final sampleFiles = [
      PdfFileInfo(
        path: p.join(tempDir.path, 'alpha.pdf'),
        name: 'alpha.pdf',
        sizeInBytes: 4096,
        lastModified: DateTime.fromMillisecondsSinceEpoch(1700000000000),
      ),
      PdfFileInfo(
        path: p.join(tempDir.path, 'beta.pdf'),
        name: 'beta.pdf',
        sizeInBytes: 8192,
        lastModified: DateTime.fromMillisecondsSinceEpoch(1700000050000),
      ),
    ];

    await PdfScannerService.instance.setFolderCollapsed('/folder/a', true);
    await PdfScannerService.instance.setFolderSort('dateDesc');
    await PdfScannerService.instance.setFileSort('nameAsc');
    await PdfScannerService.instance.updateCachedFiles(sampleFiles);

    // Simulate cold restart by resetting in-memory state
    PdfScannerService.instance.resetForTesting();
    final snapshot = await PdfScannerService.instance.loadInitialSnapshot();

    expect(snapshot.collapsedFolders, contains('/folder/a'));
    expect(snapshot.folderSort, 'dateDesc');
    expect(snapshot.fileSort, 'nameAsc');
    expect(snapshot.cachedFiles.length, 2);
    expect(
      PdfScannerService.fileListsHaveSameMetadata(snapshot.cachedFiles, sampleFiles),
      isTrue,
    );

    final modifiedFiles = [
      PdfFileInfo(
        path: sampleFiles[0].path,
        name: sampleFiles[0].name,
        sizeInBytes: 9999,
        lastModified: sampleFiles[0].lastModified,
      ),
      sampleFiles[1],
    ];
    expect(
      PdfScannerService.fileListsHaveSameMetadata(snapshot.cachedFiles, modifiedFiles),
      isFalse,
    );
  });

  test('PdfFileInfo pure-Dart date formatters, dual JSON keys, and thumbnail path cache keys', () {
    final dt = DateTime(2026, 3, 7, 9, 5, 4);
    final info = PdfFileInfo(
      path: '/Users/yin/Docs/report.pdf',
      name: 'report.pdf',
      sizeInBytes: 2048,
      lastModified: dt,
    );
    expect(info.formattedDate, '2026-03-07');
    expect(info.formattedDateTimeShort, '2026-03-07 09:05');
    expect(info.formattedDateTimeFull, '2026-03-07 09:05:04');

    // Legacy open_tabs.json format compatibility
    final fromLegacy = PdfFileInfo.fromJson({
      'path': '/Users/yin/Docs/legacy.pdf',
      'name': 'legacy.pdf',
      'sizeInBytes': 1024,
      'lastModified': dt.millisecondsSinceEpoch,
    });
    expect(fromLegacy, isNotNull);
    expect(fromLegacy!.path, '/Users/yin/Docs/legacy.pdf');
    expect(fromLegacy.sizeInBytes, 1024);

    // 128-bit 32-hex-char deterministic cache key (replaces crypto MD5)
    final keyA = PdfThumbnailService.computePathCacheKey('/Users/yin/Docs/a.pdf');
    final keyB = PdfThumbnailService.computePathCacheKey('/Users/yin/Docs/b.pdf');
    expect(keyA.length, 32);
    expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(keyA), isTrue);
    expect(keyA, isNot(equals(keyB)));
    expect(
      PdfThumbnailService.computePathCacheKey('/Users/yin/Docs/a.pdf'),
      equals(keyA),
    );
  });
}
