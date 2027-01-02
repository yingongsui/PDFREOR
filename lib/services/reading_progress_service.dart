import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../services/atomic_file_store.dart';

/// Persists and restores the last visited 1-based page number per PDF file path.
class ReadingProgressService {
  static final ReadingProgressService instance = ReadingProgressService._();
  ReadingProgressService._();

  @visibleForTesting
  ReadingProgressService.forTesting();

  static const String _fileName = 'reading_progress.json';
  static const int _maxEntries = 1000;
  static const Duration _saveDebounce = Duration(milliseconds: 350);

  final LinkedHashMap<String, int> _pageByPath = LinkedHashMap<String, int>();
  final LinkedHashMap<String, double> _zoomByPath = LinkedHashMap<String, double>();
  final LinkedHashMap<String, bool> _hasOutlineByPath = LinkedHashMap<String, bool>();
  Directory? _storageDirOverride;
  Future<void>? _initFuture;
  bool _loadFailed = false;
  bool _dirty = false;
  Timer? _debounceTimer;
  Future<void> _writeQueue = Future.value();

  Future<File> _getFile() async {
    final dir = _storageDirOverride ?? await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  void _trimLru<T>(LinkedHashMap<String, T> map) {
    while (map.length > _maxEntries) {
      map.remove(map.keys.first);
    }
  }

  void _touchLru<T>(LinkedHashMap<String, T> map, String key, T value) {
    map.remove(key);
    map[key] = value;
    _trimLru(map);
  }

  /// Loads persisted reading progress from disk.
  Future<void> init({Directory? storageDirOverride}) {
    if (storageDirOverride != null) {
      _storageDirOverride = storageDirOverride;
    }
    return _initFuture ??= _loadFromDisk();
  }

  Future<void> _loadFromDisk() async {
    try {
      final file = await _getFile();
      if (await file.exists()) {
        final content = await file.readAsString();
        final decoded = jsonDecode(content);
        if (decoded is Map<String, dynamic>) {
          final rawPages = decoded['pages'];
          if (rawPages is Map<String, dynamic>) {
            for (final entry in rawPages.entries) {
              final page = (entry.value as num?)?.toInt() ?? 1;
              if (entry.key.isNotEmpty &&
                  page > 1 &&
                  !_pageByPath.containsKey(entry.key)) {
                _pageByPath[entry.key] = page;
              }
            }
            _trimLru(_pageByPath);
          }
          final rawZooms = decoded['zooms'];
          if (rawZooms is Map<String, dynamic>) {
            for (final entry in rawZooms.entries) {
              final zoom = (entry.value as num?)?.toDouble();
              if (entry.key.isNotEmpty &&
                  zoom != null &&
                  zoom > 0.05 &&
                  zoom < 50.0 &&
                  !_zoomByPath.containsKey(entry.key)) {
                _zoomByPath[entry.key] = zoom;
              }
            }
            _trimLru(_zoomByPath);
          }
          final rawOutlines = decoded['outlines'];
          if (rawOutlines is Map<String, dynamic>) {
            for (final entry in rawOutlines.entries) {
              final hasOutline = entry.value;
              if (entry.key.isNotEmpty &&
                  hasOutline is bool &&
                  !_hasOutlineByPath.containsKey(entry.key)) {
                _hasOutlineByPath[entry.key] = hasOutline;
              }
            }
            _trimLru(_hasOutlineByPath);
          }
        }
      }
      _loadFailed = false;
    } catch (e) {
      _loadFailed = true;
      _initFuture = null;
      debugPrint('Error loading reading progress: $e');
    }
  }

  /// Returns the last visited 1-based page number for [filePath], defaulting to 1.
  int getLastPage(String filePath) {
    if (filePath.isEmpty) return 1;
    final page = _pageByPath.remove(filePath);
    if (page == null) return 1;
    _pageByPath[filePath] = page;
    if (page <= 1) return 1;
    return page;
  }

  /// Records [pageNumber] (1-based) as the last visited page for [filePath].
  void saveLastPage(String filePath, int pageNumber, {bool immediate = false}) {
    if (filePath.isEmpty) return;
    final normalized = pageNumber < 1 ? 1 : pageNumber;

    if (normalized <= 1) {
      if (_pageByPath.remove(filePath) == null) {
        return;
      }
    } else {
      final prev = _pageByPath[filePath];
      _touchLru(_pageByPath, filePath, normalized);
      if (prev == normalized) {
        return;
      }
    }

    _dirty = true;
    if (immediate) {
      flush().ignore();
    } else {
      _schedulePersist();
    }
  }

  /// Returns the last recorded zoom level for [filePath], or null if unset.
  double? getLastZoom(String filePath) {
    if (filePath.isEmpty) return null;
    final zoom = _zoomByPath.remove(filePath);
    if (zoom != null) {
      _zoomByPath[filePath] = zoom;
    }
    return zoom;
  }

  /// Records [zoom] level for [filePath].
  void saveLastZoom(String filePath, double zoom, {bool immediate = false}) {
    if (filePath.isEmpty || zoom <= 0.05 || zoom > 50.0) return;
    final existing = _zoomByPath[filePath];
    if (existing != null && (existing - zoom).abs() < 0.005) {
      return;
    }
    _touchLru(_zoomByPath, filePath, zoom);

    _dirty = true;
    if (immediate) {
      flush().ignore();
    } else {
      _schedulePersist();
    }
  }

  /// Returns cached outline presence for [filePath], or null if never inspected.
  bool? getHasOutline(String filePath) {
    if (filePath.isEmpty) return null;
    final cached = _hasOutlineByPath.remove(filePath);
    if (cached != null) {
      _hasOutlineByPath[filePath] = cached;
    }
    return cached;
  }

  /// Persists whether [filePath] contains an embedded PDF outline.
  void saveHasOutline(String filePath, bool hasOutline) {
    if (filePath.isEmpty) return;
    final prev = _hasOutlineByPath[filePath];
    if (prev == hasOutline) return;
    _touchLru(_hasOutlineByPath, filePath, hasOutline);
    _dirty = true;
    _schedulePersist();
  }

  /// Migrates saved reading progress from [oldPath] to [newPath] on rename or move.
  void renamePath(String oldPath, String newPath) {
    if (oldPath.isEmpty || newPath.isEmpty || oldPath == newPath) return;
    final savedPage = _pageByPath.remove(oldPath);
    if (savedPage != null) {
      _pageByPath.remove(newPath);
      _pageByPath[newPath] = savedPage;
      _dirty = true;
    }
    final savedZoom = _zoomByPath.remove(oldPath);
    if (savedZoom != null) {
      _zoomByPath.remove(newPath);
      _zoomByPath[newPath] = savedZoom;
      _dirty = true;
    }
    final savedOutline = _hasOutlineByPath.remove(oldPath);
    if (savedOutline != null) {
      _hasOutlineByPath.remove(newPath);
      _hasOutlineByPath[newPath] = savedOutline;
      _dirty = true;
    }
    if (_dirty) {
      _schedulePersist();
    }
  }

  /// Removes saved reading progress when a file is deleted.
  void removePath(String filePath) {
    if (filePath.isEmpty) return;
    bool changed = false;
    if (_pageByPath.remove(filePath) != null) changed = true;
    if (_zoomByPath.remove(filePath) != null) changed = true;
    if (_hasOutlineByPath.remove(filePath) != null) changed = true;
    if (changed) {
      _dirty = true;
      _schedulePersist();
    }
  }

  void _schedulePersist({Duration delay = _saveDebounce}) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(delay, () {
      flush().ignore();
    });
  }

  /// Immediately writes any pending reading progress updates to disk.
  Future<void> flush() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    if (!_dirty || _loadFailed) return _writeQueue;

    final pagesSnapshot = Map<String, int>.from(_pageByPath);
    final zoomsSnapshot = Map<String, double>.from(_zoomByPath);
    final outlinesSnapshot = Map<String, bool>.from(_hasOutlineByPath);
    _dirty = false;
    _writeQueue = _writeQueue.then((_) async {
      try {
        final file = await _getFile();
        final payload = jsonEncode({
          'pages': pagesSnapshot,
          'zooms': zoomsSnapshot,
          'outlines': outlinesSnapshot,
        });
        await AtomicFileStore.writeString(file, payload);
      } catch (e) {
        _dirty = true;
        _schedulePersist(delay: const Duration(seconds: 5));
        debugPrint('Error persisting reading progress: $e');
      }
    });
    return _writeQueue;
  }
}

