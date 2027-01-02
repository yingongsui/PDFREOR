import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/pdf_file_info.dart';
import 'atomic_file_store.dart';

class PdfScannerService {
  static final PdfScannerService instance = PdfScannerService._internal();
  PdfScannerService._internal();

  static const _channel = MethodChannel('com.yin.pdfreor/stylus');
  static const _libraryFileName = 'pdf_library.json';
  static const _cacheFileName = 'pdf_library_cache.json';
  Set<String> _customFolders = {};
  Set<String> _importedFilePaths = {};
  Set<String> _collapsedFolders = {};
  Set<String> _hiddenFolders = {};
  List<PdfFileInfo> _cachedFiles = [];
  String _folderSort = 'nameAsc';
  String _fileSort = 'dateDesc';
  Future<void>? _loadFuture;
  bool _loadFailed = false;

  /// Compares two PDF file lists by path, byte size, and modification timestamp.
  static bool areFileListsIdentical(List<PdfFileInfo> a, List<PdfFileInfo> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    final mapA = <String, PdfFileInfo>{for (final f in a) f.path: f};
    if (mapA.length != b.length) {
      // Fallback for duplicate paths if any
      for (int i = 0; i < a.length; i++) {
        if (a[i].path != b[i].path ||
            a[i].sizeInBytes != b[i].sizeInBytes ||
            a[i].lastModified.millisecondsSinceEpoch !=
                b[i].lastModified.millisecondsSinceEpoch) {
          return false;
        }
      }
      return true;
    }
    for (final fb in b) {
      final fa = mapA[fb.path];
      if (fa == null ||
          fa.sizeInBytes != fb.sizeInBytes ||
          fa.lastModified.millisecondsSinceEpoch !=
              fb.lastModified.millisecondsSinceEpoch) {
        return false;
      }
    }
    return true;
  }

  static String normalizeFolderPath(String path) {
    var normalized = path.trim();
    final sep = Platform.pathSeparator;
    while (normalized.length > 1 &&
        (normalized.endsWith(sep) || normalized.endsWith('/'))) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }

  static bool isPathInHiddenFolders(
    String candidatePath,
    Iterable<String> hiddenFolders,
  ) {
    final candidate = normalizeFolderPath(candidatePath);
    if (candidate.isEmpty || hiddenFolders.isEmpty) return false;
    final sep = Platform.pathSeparator;
    for (final rawHidden in hiddenFolders) {
      final hidden = normalizeFolderPath(rawHidden);
      if (hidden.isEmpty || hidden == sep || hidden == '/') continue;
      if (candidate == hidden || candidate.startsWith('$hidden$sep')) {
        return true;
      }
    }
    return false;
  }

  Future<void> _ensureLibraryLoaded() {
    return _loadFuture ??= _loadLibraryFromDisk();
  }

  Future<void> _loadLibraryFromDisk() async {
    try {
      final docDir = await getApplicationDocumentsDirectory();
      final file = File('${docDir.path}/$_libraryFileName');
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
        _loadFailed = false;
      }

      final cacheFile = File('${docDir.path}/$_cacheFileName');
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
        for (final item in rawCachedFiles) {
          if (item is Map) {
            final info = PdfFileInfo.fromJson(Map<String, dynamic>.from(item));
            if (info.path.isNotEmpty) {
              parsed.add(info);
            }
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
      final docDir = await getApplicationDocumentsDirectory();
      final file = File('${docDir.path}/$_libraryFileName');
      final data = {
        'customFolders': _customFolders.toList(),
        'importedFilePaths': _importedFilePaths.toList(),
        'collapsedFolders': _collapsedFolders.toList(),
        'hiddenFolders': _hiddenFolders.toList(),
        'folderSort': _folderSort,
        'fileSort': _fileSort,
      };
      await AtomicFileStore.writeString(file, jsonEncode(data));
    } catch (_) {}
  }

  Future<void> _saveCachedFilesToDisk() async {
    if (_loadFailed) return;
    try {
      final docDir = await getApplicationDocumentsDirectory();
      final cacheFile = File('${docDir.path}/$_cacheFileName');
      await AtomicFileStore.writeString(
        cacheFile,
        jsonEncode(_cachedFiles.map((f) => f.toJson()).toList()),
      );
    } catch (_) {}
  }

  /// Loads all persisted library preferences and the last scanned file snapshot in one call.
  Future<({
    Set<String> collapsedFolders,
    Set<String> hiddenFolders,
    String folderSort,
    String fileSort,
    List<PdfFileInfo> cachedFiles,
  })> loadLibraryBootstrap() async {
    await _ensureLibraryLoaded();
    return (
      collapsedFolders: Set<String>.from(_collapsedFolders),
      hiddenFolders: Set<String>.from(_hiddenFolders),
      folderSort: _folderSort,
      fileSort: _fileSort,
      cachedFiles: List<PdfFileInfo>.from(_cachedFiles),
    );
  }

  Future<void> saveCachedFiles(List<PdfFileInfo> files) async {
    await _ensureLibraryLoaded();
    _cachedFiles = List<PdfFileInfo>.from(files);
    await _saveCachedFilesToDisk();
  }

  Future<Set<String>> getCollapsedFolders() async {
    await _ensureLibraryLoaded();
    return Set.from(_collapsedFolders);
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
        normalized == Platform.pathSeparator ||
        normalized == 'Root Directory') {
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
    if (_hiddenFolders.remove(normalized)) {
      await _saveLibrary();
      return true;
    }
    return false;
  }

  Future<void> clearHiddenFolders() async {
    await _ensureLibraryLoaded();
    if (_hiddenFolders.isEmpty) return;
    _hiddenFolders.clear();
    await _saveLibrary();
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

  Future<String> getFolderSort() async {
    await _ensureLibraryLoaded();
    return _folderSort;
  }

  Future<void> setFolderSort(String sort) async {
    await _ensureLibraryLoaded();
    _folderSort = sort;
    await _saveLibrary();
  }

  Future<String> getFileSort() async {
    await _ensureLibraryLoaded();
    return _fileSort;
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

  /// Check whether appropriate storage permissions are granted.
  Future<bool> hasStoragePermission() async {
    if (!Platform.isAndroid) {
      return true;
    }

    final isManageGranted = await Permission.manageExternalStorage.isGranted;
    if (isManageGranted) return true;

    final isStorageGranted = await Permission.storage.isGranted;
    return isStorageGranted;
  }

  /// Request storage permissions. Returns true if granted.
  Future<bool> requestStoragePermission() async {
    if (!Platform.isAndroid) {
      return true;
    }

    var status = await Permission.manageExternalStorage.request();
    if (status.isGranted) return true;

    status = await Permission.storage.request();
    return status.isGranted;
  }

  /// Open app settings page if permission was permanently denied.
  Future<bool> openSettings() async {
    return await openAppSettings();
  }

  /// Discover all storage volumes (Internal + SD Card + User Custom Folders).
  Future<List<Directory>> _getStorageDirectoriesToScan() async {
    final directoriesToScan = <Directory>[];

    if (Platform.isAndroid) {
      try {
        final List<dynamic>? volumes =
            await _channel.invokeMethod<List<dynamic>>('getStorageVolumes');
        if (volumes != null) {
          for (final vol in volumes) {
            if (vol is String && vol.isNotEmpty) {
              final d = Directory(vol);
              if (await d.exists() && !directoriesToScan.any((x) => x.path == d.path)) {
                directoriesToScan.add(d);
              }
            }
          }
        }
      } catch (_) {}

      final rootStorage = Directory('/storage/emulated/0');
      if (await rootStorage.exists() &&
          !directoriesToScan.any((d) => d.path == rootStorage.path)) {
        directoriesToScan.add(rootStorage);
      }

      try {
        final extDirs = await getExternalStorageDirectories();
        if (extDirs != null) {
          for (final dir in extDirs) {
            final parts = dir.path.split('/Android/');
            if (parts.isNotEmpty) {
              final volumeRoot = Directory(parts[0]);
              if (await volumeRoot.exists() &&
                  !directoriesToScan.any((d) => d.path == volumeRoot.path)) {
                directoriesToScan.add(volumeRoot);
              }
            }
          }
        }
      } catch (_) {}
    }

    await _ensureLibraryLoaded();
    for (final folderPath in _customFolders) {
      final dir = Directory(folderPath);
      if (await dir.exists() && !directoriesToScan.any((d) => d.path == dir.path)) {
        directoriesToScan.add(dir);
      }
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

    final results = await Isolate.run(
      () => _scanPathsInBackground(rootPaths, importedSnapshot, hiddenSnapshot),
    );
    _cachedFiles = results;
    _saveCachedFilesToDisk().ignore();
    return results;
  }

  /// Scan a specific user-selected directory in a background isolate.
  Future<List<PdfFileInfo>> scanCustomDirectory(String directoryPath) async {
    final normalized = normalizeFolderPath(directoryPath);
    if (normalized.isEmpty) return [];
    final dir = Directory(normalized);
    if (!await dir.exists()) return [];

    await addCustomFolder(normalized);
    final hiddenSnapshot = _hiddenFolders.toList();
    return Isolate.run(
      () => _scanPathsInBackground([normalized], const [], hiddenSnapshot),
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
    } catch (_) {}
    return [];
  }

  /// Converts a [Uri] returned by [FilePicker.pickDirectory] into a local
  /// filesystem path usable by [Directory] and hidden-folder matching.
  static String? resolvePickedDirectoryUri(
    Uri uri, {
    String primaryStorageRoot = '/storage/emulated/0',
  }) {
    if (uri.scheme == 'file') {
      final path = normalizeFolderPath(uri.toFilePath());
      return path.isEmpty ? null : path;
    }

    if (uri.scheme.isEmpty) {
      final path = normalizeFolderPath(Uri.decodeFull(uri.path));
      return path.isEmpty ? null : path;
    }

    if (uri.scheme != 'content') {
      return null;
    }

    final segments = uri.pathSegments;
    String? docId;
    final docIndex = segments.indexOf('document');
    if (docIndex != -1 && docIndex + 1 < segments.length) {
      docId = segments[docIndex + 1];
    } else {
      final treeIndex = segments.indexOf('tree');
      if (treeIndex != -1 && treeIndex + 1 < segments.length) {
        docId = segments[treeIndex + 1];
      }
    }
    if (docId == null || docId.isEmpty) return null;

    final root = normalizeFolderPath(primaryStorageRoot);

    if (uri.host == 'com.android.externalstorage.documents') {
      final colonIdx = docId.indexOf(':');
      if (colonIdx == -1) {
        final lower = docId.toLowerCase();
        if (lower == 'primary') return root;
        if (lower == 'home') return '$root/Documents';
        return null;
      }

      final volumeId = docId.substring(0, colonIdx);
      var relPath = docId.substring(colonIdx + 1);
      while (relPath.startsWith('/')) {
        relPath = relPath.substring(1);
      }
      while (relPath.endsWith('/')) {
        relPath = relPath.substring(0, relPath.length - 1);
      }

      final lowerVol = volumeId.toLowerCase();
      if (lowerVol == 'primary') {
        return relPath.isEmpty ? root : normalizeFolderPath('$root/$relPath');
      }
      if (lowerVol == 'home') {
        return relPath.isEmpty
            ? '$root/Documents'
            : normalizeFolderPath('$root/Documents/$relPath');
      }
      if (volumeId.isNotEmpty) {
        return relPath.isEmpty
            ? '/storage/$volumeId'
            : normalizeFolderPath('/storage/$volumeId/$relPath');
      }
      return null;
    }

    if (uri.host == 'com.android.providers.downloads.documents') {
      if (docId == 'downloads') {
        return '$root/Download';
      }
      if (docId.startsWith('raw:')) {
        final rawPath = normalizeFolderPath(docId.substring(4));
        return rawPath.isEmpty ? null : rawPath;
      }
      return null;
    }

    return null;
  }

  /// Let user pick a folder to scan.
  Future<String?> pickDirectory() async {
    try {
      final uri = await FilePicker.pickDirectory();
      if (uri == null) return null;

      var primaryStorageRoot = '/storage/emulated/0';
      if (Platform.isAndroid) {
        try {
          final List<dynamic>? volumes =
              await _channel.invokeMethod<List<dynamic>>('getStorageVolumes');
          if (volumes != null) {
            for (final vol in volumes) {
              if (vol is String && vol.isNotEmpty) {
                primaryStorageRoot = vol;
                break;
              }
            }
          }
        } catch (_) {}
      }

      return resolvePickedDirectoryUri(
        uri,
        primaryStorageRoot: primaryStorageRoot,
      );
    } catch (_) {
      return null;
    }
  }

  /// Exposed for unit tests verifying hidden-folder filtering during scan.
  static List<PdfFileInfo> scanPathsInBackgroundForTest(
    List<String> rootPaths,
    List<String> importedPaths, [
    List<String> hiddenFolders = const [],
  ]) =>
      _scanPathsInBackground(rootPaths, importedPaths, hiddenFolders);

  /// Pure isolate-safe recursive scanner using an O(1) `Queue<Directory>`.
  static List<PdfFileInfo> _scanPathsInBackground(
    List<String> rootPaths,
    List<String> importedPaths,
    List<String> hiddenFolders,
  ) {
    const skipFolders = {
      'Android/data',
      'Android/obb',
      'node_modules',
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
        if (candidate == hidden || candidate.startsWith('$hidden$sep')) {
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
