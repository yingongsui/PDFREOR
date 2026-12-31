import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../models/pdf_file_info.dart';
import 'app_data_directory.dart';
import 'atomic_file_store.dart';

class PdfLibrarySnapshot {
  final Set<String> collapsedFolders;
  final Set<String> hiddenFolders;
  final String folderSort;
  final String fileSort;
  final List<PdfFileInfo> cachedFiles;

  const PdfLibrarySnapshot({
    required this.collapsedFolders,
    required this.hiddenFolders,
    required this.folderSort,
    required this.fileSort,
    required this.cachedFiles,
  });
}

class PdfScannerService {
  static final PdfScannerService instance = PdfScannerService._internal();
  PdfScannerService._internal();

  static const _libraryFileName = 'pdf_library.json';
  static const _cacheFileName = 'pdf_library_cache.json';
  static const int _maxCachedScanFiles = 2000;
  Set<String> _customFolders = {};
  Set<String> _importedFilePaths = {};
  Set<String> _collapsedFolders = {};
  Set<String> _hiddenFolders = {};
  List<PdfFileInfo> _cachedFiles = [];
  String _folderSort = 'nameAsc';
  String _fileSort = 'dateDesc';
  Future<void>? _loadFuture;
  bool _loadFailed = false;

  @visibleForTesting
  void resetForTesting() {
    _customFolders = {};
    _importedFilePaths = {};
    _collapsedFolders = {};
    _hiddenFolders = {};
    _cachedFiles = [];
    _folderSort = 'nameAsc';
    _fileSort = 'dateDesc';
    _loadFuture = null;
    _loadFailed = false;
  }

  static bool fileListsHaveSameMetadata(
    List<PdfFileInfo> a,
    List<PdfFileInfo> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (!a[i].hasSameMetadata(b[i])) return false;
    }
    return true;
  }

  static String folderDisplayName(String folderPath) {
    final baseName = p.basename(normalizeFolderPath(folderPath));
    return baseName.isNotEmpty ? baseName : folderPath;
  }

  static String normalizeFolderPath(String folderPath) {
    var trimmed = folderPath.trim();
    if (trimmed.isEmpty) return '';
    while (trimmed.length > 1 &&
        (trimmed.endsWith('/') || trimmed.endsWith(r'\'))) {
      if (RegExp(r'^[A-Za-z]:[\\/]$').hasMatch(trimmed)) {
        break;
      }
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static bool isFolderOrSubfolderHidden(
    String folderPath,
    Iterable<String> hiddenFolders,
  ) {
    final target = normalizeFolderPath(folderPath);
    if (target.isEmpty) return false;
    for (final rawHidden in hiddenFolders) {
      final hidden = normalizeFolderPath(rawHidden);
      if (hidden.isEmpty) continue;
      if (target == hidden ||
          target.startsWith('$hidden/') ||
          target.startsWith('$hidden\\')) {
        return true;
      }
    }
    return false;
  }

  Future<File> _getLibraryFile() {
    return AppDataDirectory.resolveFile(_libraryFileName);
  }

  Future<File> _getCacheFile() {
    return AppDataDirectory.resolveFile(_cacheFileName);
  }

  Future<void> _ensureLibraryLoaded() {
    return _loadFuture ??= _loadLibraryFromDisk();
  }

  Future<void> _loadLibraryFromDisk() async {
    try {
      final file = await _getLibraryFile();
      List<dynamic>? legacyCachedFiles;
      if (await file.exists()) {
        final content = await file.readAsString();
        final map = jsonDecode(content) as Map<String, dynamic>;
        if (map['customFolders'] is List) {
          _customFolders = (map['customFolders'] as List).map((e) => e.toString()).toSet();
        }
        if (map['importedFilePaths'] is List) {
          _importedFilePaths = (map['importedFilePaths'] as List).map((e) => e.toString()).toSet();
        }
        if (map['collapsedFolders'] is List) {
          _collapsedFolders = (map['collapsedFolders'] as List).map((e) => e.toString()).toSet();
        }
        if (map['hiddenFolders'] is List) {
          _hiddenFolders = (map['hiddenFolders'] as List)
              .map((e) => normalizeFolderPath(e.toString()))
              .where((p) => p.isNotEmpty)
              .toSet();
        }
        if (map['folderSort'] is String) {
          _folderSort = map['folderSort'] as String;
        }
        if (map['fileSort'] is String) {
          _fileSort = map['fileSort'] as String;
        }
        if (map['cachedFiles'] is List) {
          legacyCachedFiles = map['cachedFiles'] as List;
        }
      }
      _loadFailed = false;

      final cacheFile = await _getCacheFile();
      List<dynamic>? rawCachedFiles;
      if (await cacheFile.exists()) {
        try {
          final cacheContent = await cacheFile.readAsString();
          final decoded = jsonDecode(cacheContent);
          if (decoded is List) {
            rawCachedFiles = decoded;
          }
        } catch (e) {
          debugPrint('Error loading pdf library cache: $e');
        }
      }
      rawCachedFiles ??= legacyCachedFiles;
      if (rawCachedFiles != null) {
        final parsed = <PdfFileInfo>[];
        final seen = <String>{};
        for (final raw in rawCachedFiles) {
          final item = PdfFileInfo.fromJson(raw);
          if (item != null && seen.add(item.path)) {
            parsed.add(item);
          }
        }
        _cachedFiles = parsed;
      }
    } catch (e, stack) {
      _loadFailed = true;
      _loadFuture = null;
      debugPrint('Error loading pdf library from disk: $e\n$stack');
    }
  }

  Future<void> _saveLibrary() async {
    if (_loadFailed) return;
    try {
      final file = await _getLibraryFile();
      final data = {
        'customFolders': _customFolders.toList(),
        'importedFilePaths': _importedFilePaths.toList(),
        'collapsedFolders': _collapsedFolders.toList(),
        'hiddenFolders': _hiddenFolders.toList(),
        'folderSort': _folderSort,
        'fileSort': _fileSort,
      };
      await AtomicFileStore.writeString(file, jsonEncode(data));
    } catch (e) {
      debugPrint('Error saving pdf library: $e');
    }
  }

  Future<void> _saveCachedFilesToDisk() async {
    if (_loadFailed) return;
    try {
      final cacheFile = await _getCacheFile();
      final cappedCache = _cachedFiles.length > _maxCachedScanFiles
          ? _cachedFiles.sublist(0, _maxCachedScanFiles)
          : _cachedFiles;
      await AtomicFileStore.writeString(
        cacheFile,
        jsonEncode(cappedCache.map((f) => f.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('Error saving pdf library cache: $e');
    }
  }

  Future<PdfLibrarySnapshot> loadInitialSnapshot() async {
    await _ensureLibraryLoaded();
    return PdfLibrarySnapshot(
      collapsedFolders: Set<String>.from(_collapsedFolders),
      hiddenFolders: Set<String>.from(_hiddenFolders),
      folderSort: _folderSort,
      fileSort: _fileSort,
      cachedFiles: List<PdfFileInfo>.from(_cachedFiles),
    );
  }

  Future<void> updateCachedFiles(List<PdfFileInfo> files) async {
    await _ensureLibraryLoaded();
    final capped = files.length > _maxCachedScanFiles
        ? files.sublist(0, _maxCachedScanFiles)
        : List<PdfFileInfo>.from(files);
    if (fileListsHaveSameMetadata(_cachedFiles, capped)) {
      return;
    }
    _cachedFiles = capped;
    await _saveCachedFilesToDisk();
  }

  Future<void> setFolderCollapsed(String folderPath, bool isCollapsed) async {
    await _ensureLibraryLoaded();
    if (isCollapsed) {
      _collapsedFolders.add(folderPath);
    } else {
      _collapsedFolders.remove(folderPath);
    }
    await _saveLibrary();
  }

  Future<void> setAllFoldersCollapsed(Iterable<String> folderPaths, bool isCollapsed) async {
    await _ensureLibraryLoaded();
    if (isCollapsed) {
      _collapsedFolders.addAll(folderPaths);
    } else {
      _collapsedFolders.removeAll(folderPaths);
    }
    await _saveLibrary();
  }

  Future<Set<String>> getHiddenFolders() async {
    await _ensureLibraryLoaded();
    return Set.from(_hiddenFolders);
  }

  Future<bool> addHiddenFolder(String folderPath) async {
    await _ensureLibraryLoaded();
    final normalized = normalizeFolderPath(folderPath);
    if (normalized.isEmpty ||
        normalized == '/' ||
        normalized == 'Root Directory' ||
        RegExp(r'^[A-Za-z]:[\\/]?$').hasMatch(normalized)) {
      return false;
    }
    if (_hiddenFolders.add(normalized)) {
      await _saveLibrary();
      return true;
    }
    return false;
  }

  Future<bool> removeHiddenFolder(String folderPath) async {
    await _ensureLibraryLoaded();
    final normalized = normalizeFolderPath(folderPath);
    if (_hiddenFolders.remove(normalized) || _hiddenFolders.remove(folderPath)) {
      await _saveLibrary();
      return true;
    }
    return false;
  }

  Future<void> setFolderHidden(String folderPath, bool isHidden) async {
    if (isHidden) {
      await addHiddenFolder(folderPath);
    } else {
      await removeHiddenFolder(folderPath);
    }
  }

  Future<void> clearHiddenFolders() async {
    await _ensureLibraryLoaded();
    if (_hiddenFolders.isNotEmpty) {
      _hiddenFolders.clear();
      await _saveLibrary();
    }
  }

  Future<void> setFolderSort(String sort) async {
    await _ensureLibraryLoaded();
    _folderSort = sort;
    await _saveLibrary();
  }

  Future<void> setFileSort(String sort) async {
    await _ensureLibraryLoaded();
    _fileSort = sort;
    await _saveLibrary();
  }

  Future<void> addCustomFolder(String path) async {
    await _ensureLibraryLoaded();
    _customFolders.add(path);
    await _saveLibrary();
  }

  Future<void> addImportedFilePaths(Iterable<String> paths) async {
    await _ensureLibraryLoaded();
    _importedFilePaths.addAll(paths);
    await _saveLibrary();
  }

  Future<void> removeImportedFilePaths(Iterable<String> paths) async {
    await _ensureLibraryLoaded();
    bool changed = false;
    for (final path in paths) {
      if (_importedFilePaths.remove(path)) {
        changed = true;
      }
    }
    if (changed) {
      await _saveLibrary();
    }
  }

  Future<void> renameImportedFilePath(String oldPath, String newPath) async {
    await _ensureLibraryLoaded();
    if (_importedFilePaths.remove(oldPath)) {
      _importedFilePaths.add(newPath);
      await _saveLibrary();
    }
  }

  /// Discover default desktop folders (Documents, Downloads) and user custom folders.
  Future<List<Directory>> _getStorageDirectoriesToScan() async {
    final directoriesToScan = <Directory>[];

    try {
      final docDir = await getApplicationDocumentsDirectory();
      if (await docDir.exists()) {
        directoriesToScan.add(docDir);
      }
    } catch (_) {}
    try {
      final downloadDir = await getDownloadsDirectory();
      if (downloadDir != null &&
          await downloadDir.exists() &&
          !directoriesToScan.any((d) => d.path == downloadDir.path)) {
        directoriesToScan.add(downloadDir);
      }
    } catch (_) {}

    await _ensureLibraryLoaded();
    for (final folderPath in _customFolders) {
      try {
        final dir = Directory(folderPath);
        if (await dir.exists() && !directoriesToScan.any((d) => d.path == dir.path)) {
          directoriesToScan.add(dir);
        }
      } catch (_) {}
    }

    // Remove redundant child paths when a parent directory is already queued for recursive scan
    final sep = Platform.pathSeparator;
    final sortedPaths = directoriesToScan.map((d) => d.path).toList()
      ..sort((a, b) => a.length.compareTo(b.length));
    final deduplicated = <Directory>[];
    for (final candidate in sortedPaths) {
      final coveredByParent = deduplicated.any((parent) {
        final pPath = parent.path;
        return candidate == pPath || candidate.startsWith('$pPath$sep');
      });
      if (!coveredByParent) {
        deduplicated.add(Directory(candidate));
      }
    }

    return deduplicated;
  }

  /// Scan storage for PDF files in a background isolate so UI stays 60/120fps smooth.
  Future<List<PdfFileInfo>> scanStorage() async {
    final directoriesToScan = await _getStorageDirectoriesToScan();
    await _ensureLibraryLoaded();

    final rootPaths = directoriesToScan.map((d) => d.path).toList();
    final importedSnapshot = _importedFilePaths.toList();
    final hiddenSnapshot = _hiddenFolders.toList();

    final scanned = await Isolate.run(
      () => _scanPathsInBackground(rootPaths, importedSnapshot, hiddenSnapshot),
    );
    await updateCachedFiles(scanned);
    return scanned;
  }

  /// Scan a specific user-selected directory in a background isolate.
  Future<List<PdfFileInfo>> scanCustomDirectory(String directoryPath) async {
    await addCustomFolder(directoryPath);
    await setFolderHidden(directoryPath, false);
    final dir = Directory(directoryPath);
    if (!await dir.exists()) return [];
    final hiddenSnapshot = _hiddenFolders.toList();

    return Isolate.run(
      () => _scanPathsInBackground([directoryPath], const [], hiddenSnapshot),
    );
  }

  /// Let user manually pick one or more PDF files via system file picker.
  Future<List<PdfFileInfo>> pickPdfFiles() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (files.isNotEmpty) {
        final List<PdfFileInfo> list = [];
        for (final file in files) {
          if (file.path != null) {
            final ioFile = File(file.path!);
            if (await ioFile.exists()) {
              list.add(PdfFileInfo.fromFile(ioFile));
            }
          }
        }
        return list;
      }
    } catch (e, stack) {
      debugPrint('Error picking PDF files: $e\n$stack');
    }
    return [];
  }

  /// Let user pick a folder to scan.
  Future<String?> pickDirectory() async {
    try {
      final uri = await FilePicker.pickDirectory();
      return directoryUriToPath(uri);
    } catch (e, stack) {
      debugPrint('Error picking directory: $e\n$stack');
      return null;
    }
  }

  /// Converts a file URI returned by [FilePicker.pickDirectory] into a normalized directory path.
  static String? directoryUriToPath(Uri? uri, {bool? isWindows}) {
    if (uri == null || (uri.scheme.isNotEmpty && uri.scheme != 'file')) {
      return null;
    }
    final useWindows = isWindows ?? Platform.isWindows;
    var path = uri.toFilePath(windows: useWindows);
    final sep = useWindows ? r'\' : '/';
    if (path.length > 1 && path.endsWith(sep)) {
      if (!(useWindows && RegExp(r'^[A-Za-z]:\\$').hasMatch(path))) {
        path = path.substring(0, path.length - 1);
      }
    }
    return path.isEmpty ? null : path;
  }

  /// Pure isolate-safe recursive scanner using an O(1) `Queue<Directory>`.
  static List<PdfFileInfo> _scanPathsInBackground(
    List<String> rootPaths,
    List<String> importedPaths, [
    List<String> hiddenFolders = const [],
  ]) {
    const skipFolders = {
      '.thumbnails',
      '.cache',
      '.trash',
      'node_modules',
      '.git',
    };

    final sep = Platform.pathSeparator;
    final normalizedHidden = [
      for (final h in hiddenFolders)
        if (normalizeFolderPath(h) case final nh
            when nh.isNotEmpty && nh != sep && nh != '/')
          nh,
    ];

    bool isHiddenNormalized(String rawPath) {
      if (normalizedHidden.isEmpty) return false;
      final candidate = normalizeFolderPath(rawPath);
      if (candidate.isEmpty) return false;
      for (final hidden in normalizedHidden) {
        if (candidate == hidden ||
            candidate.startsWith('$hidden/') ||
            candidate.startsWith('$hidden\\')) {
          return true;
        }
      }
      return false;
    }

    final Map<String, PdfFileInfo> foundFiles = {};
    final Queue<Directory> queue = Queue<Directory>();

    for (final root in rootPaths) {
      if (isHiddenNormalized(root)) continue;
      final d = Directory(root);
      if (d.existsSync()) {
        queue.add(d);
      }
    }

    while (queue.isNotEmpty) {
      final currentDir = queue.removeFirst();
      try {
        final entities = currentDir.listSync(followLinks: false);
        for (final entity in entities) {
          try {
            final path = entity.path;
            final lastIdx = path.lastIndexOf(sep);
            final basename = lastIdx != -1 ? path.substring(lastIdx + 1) : path;

            // Skip hidden files/directories (starting with .)
            if (basename.startsWith('.')) continue;

            if (entity is File) {
              if (path.length > 4 && path.substring(path.length - 4).toLowerCase() == '.pdf') {
                if (!foundFiles.containsKey(path)) {
                  foundFiles[path] = PdfFileInfo.fromFile(entity);
                }
              }
            } else if (entity is Directory) {
              bool shouldSkip = isHiddenNormalized(path);
              if (!shouldSkip) {
                for (final skip in skipFolders) {
                  if (basename == skip ||
                      path.endsWith('$sep$skip') ||
                      path.contains('$sep$skip$sep')) {
                    shouldSkip = true;
                    break;
                  }
                }
              }
              if (!shouldSkip) {
                queue.add(entity);
              }
            }
          } catch (_) {}
        }
      } catch (_) {}
    }

    for (final filePath in importedPaths) {
      if (isHiddenNormalized(filePath)) continue;
      if (!foundFiles.containsKey(filePath)) {
        try {
          final file = File(filePath);
          if (file.existsSync()) {
            foundFiles[filePath] = PdfFileInfo.fromFile(file);
          }
        } catch (_) {}
      }
    }

    final resultList = foundFiles.values.toList();
    resultList.sort((a, b) => b.lastModified.compareTo(a.lastModified));
    return resultList;
  }
}
