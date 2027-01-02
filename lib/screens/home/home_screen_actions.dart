part of '../home_screen.dart';

extension _HomeScreenActions on _HomeScreenState {
  void _showHomeSnackBar(
    String message, {
    Color? backgroundColor,
    Duration duration = const Duration(seconds: 3),
  }) {
    if (!mounted) return;
    AppToast.show(
      context,
      message,
      backgroundColor: backgroundColor,
      duration: duration,
    );
  }

  void _mergeDiscoveredFiles(List<PdfFileInfo> files) {
    final existingPaths = _allFiles.map((f) => f.path).toSet();
    for (final f in files) {
      if (!existingPaths.contains(f.path)) {
        _allFiles.add(f);
      }
    }
  }

  Future<void> _startScan({bool silent = false}) async {
    if (_isScanRunning) {
      _rescanPending = true;
      return;
    }
    _isScanRunning = true;

    if (!silent) {
      _refresh(() {
        _isLoading = true;
        _scanStatusText = 'Scanning local folders...';
      });
    }

    try {
      final files = await _scannerService.scanStorage();

      if (mounted) {
        final changed =
            !PdfScannerService.fileListsHaveSameMetadata(_allFiles, files);
        if (changed || _isLoading) {
          _refresh(() {
            if (changed) {
              _allFiles = files;
              final validPaths = {for (final f in files) f.path};
              _selectedFilePaths.removeWhere((p) => !validPaths.contains(p));
              if (_selectedFilePaths.isEmpty) {
                _isSelectionMode = false;
              }
              _clipboardFiles.removeWhere((f) => !validPaths.contains(f.path));
              if (_clipboardFiles.isEmpty) {
                _isCutMode = false;
              }
              _applyFilterAndSort();
            }
            _isLoading = false;
          });
        }
      }
    } catch (e, stack) {
      debugPrint('Scan error: $e\n$stack');
      if (mounted) {
        if (_isLoading) {
          _refresh(() {
            _isLoading = false;
          });
        }
        if (!silent) {
          _showHomeSnackBar('Scan error: $e');
        }
      }
    } finally {
      _isScanRunning = false;
      if (_rescanPending && mounted) {
        _rescanPending = false;
        unawaited(_startScan(silent: true));
      }
    }
  }

  Future<void> _pickAndScanDirectory() async {
    final path = await _scannerService.pickDirectory();
    if (path == null) return;

    _refresh(() {
      _isLoading = true;
      _scanStatusText = 'Scanning selected folder...';
    });

    try {
      final files = await _scannerService.scanCustomDirectory(path);
      if (mounted) {
        _refresh(() {
          _hiddenFolders.remove(path);
          _mergeDiscoveredFiles(files);
          _isLoading = false;
          _applyFilterAndSort();
        });
        _scannerService.updateCachedFiles(_allFiles).ignore();
        _showHomeSnackBar('Found ${files.length} PDF files');
      }
    } catch (e) {
      if (mounted) {
        _refresh(() {
          _isLoading = false;
        });
        _showHomeSnackBar('Scan failed: $e');
      }
    }
  }

  Future<void> _importFiles() async {
    final files = await _scannerService.pickPdfFiles();
    if (files.isNotEmpty) {
      await _scannerService.addImportedFilePaths(files.map((f) => f.path));
      if (!mounted) return;
      _refresh(() {
        _mergeDiscoveredFiles(files);
        _applyFilterAndSort();
      });
      _scannerService.updateCachedFiles(_allFiles).ignore();
      _showHomeSnackBar('Imported ${files.length} files');
    }
  }


  String _folderKeyForFile(PdfFileInfo file) =>
      file.parentDirectoryPath.isNotEmpty ? file.parentDirectoryPath : 'Root Directory';

  void _applyFilterAndSort() {
    final query = _searchController.text.trim().toLowerCase();
    final visibleFiles = _hiddenFolders.isEmpty
        ? _allFiles
        : _allFiles.where(
            (f) => !PdfScannerService.isFolderOrSubfolderHidden(
              _folderKeyForFile(f),
              _hiddenFolders,
            ),
          );
    List<PdfFileInfo> list;

    if (query.isNotEmpty) {
      list = visibleFiles.where((f) => f.name.toLowerCase().contains(query)).toList();
    } else {
      list = List.from(visibleFiles);
    }

    switch (_sortType) {
      case SortType.dateDesc:
        list.sort((a, b) => b.lastModified.compareTo(a.lastModified));
        break;
      case SortType.dateAsc:
        list.sort((a, b) => a.lastModified.compareTo(b.lastModified));
        break;
      case SortType.nameAsc:
      case SortType.nameDesc:
        final lowerNames = <String, String>{
          for (final f in list) f.path: f.name.toLowerCase(),
        };
        final descending = _sortType == SortType.nameDesc;
        list.sort((a, b) {
          final cmp = lowerNames[a.path]!.compareTo(lowerNames[b.path]!);
          return descending ? -cmp : cmp;
        });
        break;
      case SortType.sizeDesc:
        list.sort((a, b) => b.sizeInBytes.compareTo(a.sizeInBytes));
        break;
      case SortType.sizeAsc:
        list.sort((a, b) => a.sizeInBytes.compareTo(b.sizeInBytes));
        break;
    }

    _filteredFiles = list;
    _cachedGroupedEntries = null;
  }

  void _pushViewerRoute(PdfFileInfo activeFile) {
    if (_isViewerRouteOpen) return;
    _isViewerRouteOpen = true;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PdfViewerScreen(file: activeFile),
      ),
    ).whenComplete(() {
      _isViewerRouteOpen = false;
      if (mounted) _refresh(() {});
    });
  }

  void _openPdfViewer(PdfFileInfo file) {
    PdfTabManager.instance.openTab(file);
    _pushViewerRoute(file);
  }

  Future<void> _openExternal(PdfFileInfo file) async {
    try {
      final res = await PlatformBridge.openFileExternally(file.path);
      if (!res.ok) {
        _showHomeSnackBar('Unable to open: ${res.message}');
      }
    } catch (e) {
      _showHomeSnackBar('Open error: $e');
    }
  }

  Future<void> _revealFileInFolder(PdfFileInfo file) async {
    final ok = await PlatformBridge.revealFileInFolder(file.path);
    if (!ok && mounted) {
      _showHomeSnackBar('Unable to reveal file in folder.');
    }
  }

  Future<void> _promptRenameFile(PdfFileInfo file) async {
    final ext = p.extension(file.path);
    final baseName = p.basenameWithoutExtension(file.path);

    final newBaseName = await showRenamePdfDialog(context, initialName: baseName, extensionText: ext);

    if (newBaseName == null || newBaseName.isEmpty || newBaseName == baseName) return;

    final newFileName = '$newBaseName$ext';
    final parentDir = File(file.path).parent;
    final newPath = p.join(parentDir.path, newFileName);

    if (await File(newPath).exists()) {
      _showHomeSnackBar(
        'A file named "$newFileName" already exists.',
        backgroundColor: Colors.red.shade700,
      );
      return;
    }

    try {
      final oldFile = File(file.path);
      final renamedFile = await oldFile.rename(newPath);

      final updatedFileInfo = PdfFileInfo.fromFile(renamedFile);

      await _scannerService.renameImportedFilePath(file.path, newPath);

      // Invalidate old thumbnail cache and update open tabs / reading progress
      PdfThumbnailService.instance.invalidate(file.path);
      PdfTabManager.instance.renameTab(file.path, updatedFileInfo);

      // Update in memory file list
      if (!mounted) return;
      _refresh(() {
        final idx = _allFiles.indexWhere((f) => f.path == file.path);
        if (idx != -1) {
          _allFiles[idx] = updatedFileInfo;
        }
        _applyFilterAndSort();
      });
      _scannerService.updateCachedFiles(_allFiles).ignore();

      _showHomeSnackBar(
        'Renamed to "$newFileName"',
        duration: const Duration(seconds: 2),
      );
    } catch (e) {
      _showHomeSnackBar(
        'Failed to rename file: $e',
        backgroundColor: Colors.red.shade700,
      );
    }
  }


  void _copySelectedFiles() {
    final files = _allFiles.where((f) => _selectedFilePaths.contains(f.path)).toList();
    if (files.isEmpty) return;
    _refresh(() {
      _clipboardFiles = files;
      _isCutMode = false;
      _isSelectionMode = false;
      _selectedFilePaths.clear();
    });
    _showHomeSnackBar(
      files.length == 1
          ? 'Copied "${files.first.name}" to clipboard'
          : 'Copied ${files.length} files to clipboard',
      duration: const Duration(seconds: 2),
    );
  }

  void _cutSelectedFiles() {
    final files = _allFiles.where((f) => _selectedFilePaths.contains(f.path)).toList();
    if (files.isEmpty) return;
    _refresh(() {
      _clipboardFiles = files;
      _isCutMode = true;
      _isSelectionMode = false;
      _selectedFilePaths.clear();
    });
    _showHomeSnackBar(
      files.length == 1
          ? 'Cut "${files.first.name}". Tap Paste on any folder banner.'
          : 'Cut ${files.length} files. Tap Paste on any folder banner.',
      duration: const Duration(seconds: 2),
    );
  }

  Future<String> _resolveUniqueDestinationPath(
    String dirPath,
    String baseName,
    String ext, {
    required bool isCopy,
  }) async {
    var destPath = p.join(dirPath, '$baseName$ext');
    if (!await File(destPath).exists()) return destPath;

    if (isCopy) {
      destPath = p.join(dirPath, '$baseName (Copy)$ext');
      if (!await File(destPath).exists()) return destPath;
    }

    int counter = isCopy ? 2 : 1;
    while (true) {
      final suffix = isCopy ? 'Copy $counter' : '$counter';
      destPath = p.join(dirPath, '$baseName ($suffix)$ext');
      if (!await File(destPath).exists()) return destPath;
      counter++;
    }
  }

  Future<void> _pasteFilesToFolder(String targetFolderPath) async {
    if (_clipboardFiles.isEmpty) return;

    final targetDir = Directory(targetFolderPath);
    if (!await targetDir.exists()) {
      try {
        await targetDir.create(recursive: true);
      } catch (e) {
        _showHomeSnackBar(
          'Cannot write to folder: $e',
          backgroundColor: Colors.red,
        );
        return;
      }
    }

    int successCount = 0;
    int failedCount = 0;
    final isCut = _isCutMode;
    final filesToProcess = List<PdfFileInfo>.from(_clipboardFiles);

    for (final sourceInfo in filesToProcess) {
      final sourcePath = sourceInfo.path;
      final sourceFile = File(sourcePath);
      if (!await sourceFile.exists()) {
        failedCount++;
        continue;
      }

      final baseName = p.basenameWithoutExtension(sourcePath);
      final ext = p.extension(sourcePath);

      try {
        if (isCut) {
          final destPath = p.join(targetDir.path, p.basename(sourcePath));
          if (!p.equals(p.normalize(destPath), p.normalize(sourcePath))) {
            final finalDestPath = await _resolveUniqueDestinationPath(
              targetDir.path,
              baseName,
              ext,
              isCopy: false,
            );
            try {
              await sourceFile.rename(finalDestPath);
            } on FileSystemException {
              await sourceFile.copy(finalDestPath);
              await sourceFile.delete();
            }
            await _scannerService.renameImportedFilePath(sourcePath, finalDestPath);
            PdfThumbnailService.instance.invalidate(sourcePath);
            try {
              PdfTabManager.instance.renameTab(
                sourcePath,
                PdfFileInfo.fromFile(File(finalDestPath)),
              );
            } catch (_) {
              ReadingProgressService.instance.renamePath(sourcePath, finalDestPath);
              PdfTabManager.instance.closeTabByPath(sourcePath);
            }
            successCount++;
          }
        } else {
          final destPath = await _resolveUniqueDestinationPath(
            targetDir.path,
            baseName,
            ext,
            isCopy: true,
          );
          await sourceFile.copy(destPath);
          successCount++;
        }
      } catch (_) {
        failedCount++;
      }
    }

    if (isCut && successCount > 0 && failedCount == 0) {
      _refresh(() {
        _clipboardFiles.clear();
        _isCutMode = false;
      });
    }

    await _startScan();

    if (successCount == 0 && failedCount == 0) {
      _showHomeSnackBar(
        'Selected file(s) are already in this folder',
        duration: const Duration(seconds: 2),
      );
    } else if (failedCount > 0) {
      _showHomeSnackBar(
        isCut
            ? 'Moved $successCount file(s), $failedCount failed'
            : 'Copied $successCount file(s), $failedCount failed',
        backgroundColor: successCount > 0 ? Colors.orange : Colors.red,
        duration: const Duration(seconds: 3),
      );
    } else {
      _showHomeSnackBar(
        isCut
            ? (successCount == 1 ? 'Moved 1 file successfully' : 'Moved $successCount files successfully')
            : (successCount == 1 ? 'Copied 1 file successfully' : 'Copied $successCount files successfully'),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 2),
      );
    }
  }

  void _onFileTap(PdfFileInfo file) {
    if (_isSelectionMode) {
      _refresh(() {
        if (_selectedFilePaths.contains(file.path)) {
          _selectedFilePaths.remove(file.path);
          if (_selectedFilePaths.isEmpty) {
            _isSelectionMode = false;
          }
        } else {
          _selectedFilePaths.add(file.path);
        }
      });
    } else {
      _openPdfViewer(file);
    }
  }

  void _onFileLongPress(PdfFileInfo file) {
    if (!_isSelectionMode) {
      _refresh(() {
        _isSelectionMode = true;
        _selectedFilePaths.add(file.path);
      });
    } else {
      _showFileContextMenu(file);
    }
  }

  void _exitSelectionMode() {
    _refresh(() {
      _isSelectionMode = false;
      _selectedFilePaths.clear();
    });
  }

  void _toggleSelectAll() {
    final allFilteredSelected = _filteredFiles.isNotEmpty &&
        _filteredFiles.every((f) => _selectedFilePaths.contains(f.path));
    _refresh(() {
      if (allFilteredSelected) {
        _selectedFilePaths.clear();
        _isSelectionMode = false;
      } else {
        _selectedFilePaths.clear();
        _selectedFilePaths.addAll(_filteredFiles.map((f) => f.path));
      }
    });
  }

  void _openSelectedFilesInReader([PdfFileInfo? targetFile]) {
    final selectedFiles = _allFiles
        .where((f) => _selectedFilePaths.contains(f.path))
        .toList();
    if (targetFile != null && !selectedFiles.any((f) => f.path == targetFile.path)) {
      selectedFiles.add(targetFile);
    }
    if (selectedFiles.isEmpty) return;

    final activeFile = targetFile ?? selectedFiles.first;
    PdfTabManager.instance.openMultipleTabs(selectedFiles, activePath: activeFile.path);
    _exitSelectionMode();
    _pushViewerRoute(activeFile);
  }

  Future<void> _deleteSelectedFiles() async {
    final count = _selectedFilePaths.length;
    if (count == 0) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(count == 1 ? 'Delete File' : 'Delete $count Files'),
        content: Text(
          count == 1
              ? 'Are you sure you want to delete this PDF file from storage?'
              : 'Are you sure you want to delete these $count PDF files from storage?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final deletedPaths = <String>{};
      for (final path in _selectedFilePaths.toList()) {
        try {
          final file = File(path);
          if (await file.exists()) {
            await file.delete();
          }
          deletedPaths.add(path);
          PdfThumbnailService.instance.invalidate(path);
          ReadingProgressService.instance.removePath(path);
          PdfTabManager.instance.closeTabByPath(path);
        } catch (_) {}
      }
      await _scannerService.removeImportedFilePaths(deletedPaths);
      if (mounted) {
        _refresh(() {
          _clipboardFiles.removeWhere((item) => deletedPaths.contains(item.path));
          if (_clipboardFiles.isEmpty) {
            _isCutMode = false;
          }
          _allFiles.removeWhere((f) => deletedPaths.contains(f.path));
          _isSelectionMode = false;
          _selectedFilePaths.clear();
          _applyFilterAndSort();
        });
        _scannerService.updateCachedFiles(_allFiles).ignore();
      }
    }
  }


  void _setFolderSort(FolderSortType type) {
    _refresh(() {
      _folderSortType = type;
      _cachedGroupedEntries = null;
    });
    _scannerService.setFolderSort(type.name);
  }

  void _setFileSort(SortType type) {
    _refresh(() {
      _sortType = type;
      _applyFilterAndSort();
    });
    _scannerService.setFileSort(type.name);
  }

  void _toggleFolderCollapse(String folderPath) {
    _refresh(() {
      final willCollapse = !_collapsedFolders.contains(folderPath);
      if (willCollapse) {
        _collapsedFolders.add(folderPath);
      } else {
        _collapsedFolders.remove(folderPath);
      }
      _scannerService.setFolderCollapsed(folderPath, willCollapse);
    });
  }

  void _toggleAllFolders(List<String> allFolders) {
    if (allFolders.isEmpty) return;
    final allCollapsed = allFolders.every((f) => _collapsedFolders.contains(f));
    _refresh(() {
      if (allCollapsed) {
        _collapsedFolders.removeAll(allFolders);
        _scannerService.setAllFoldersCollapsed(allFolders, false);
      } else {
        _collapsedFolders.addAll(allFolders);
        _scannerService.setAllFoldersCollapsed(allFolders, true);
      }
    });
  }

  void _showAddOptions() {
    showAddPdfOptionsSheet(
      context,
      onAddFiles: _importFiles,
      onAddFolder: _pickAndScanDirectory,
    );
  }

  void _showFileDetails(PdfFileInfo file) {
    showPdfFileDetailsDialog(context, file);
  }

  void _showFileContextMenu(PdfFileInfo file) {
    showPdfFileContextMenu(
      context,
      file: file,
      selectedCount: _selectedFilePaths.length,
      onOpenReader: () => _openSelectedFilesInReader(file),
      onRename: () => _promptRenameFile(file),
      onOpenExternal: () => _openExternal(file),
      onRevealInFolder: () => _revealFileInFolder(file),
      onShowDetails: () => _showFileDetails(file),
    );
  }

  void _showSortOptionsSheet() {
    showHomeSortOptionsSheet(
      context,
      initialFolderSort: _folderSortType,
      initialFileSort: _sortType,
      onFolderSortChanged: _setFolderSort,
      onFileSortChanged: _setFileSort,
    );
  }

  Future<void> _reloadHiddenFolders() async {
    final hidden = await _scannerService.getHiddenFolders();
    if (!mounted) return;
    final removedAny = _hiddenFolders.any((h) => !hidden.contains(h));
    _refresh(() {
      _hiddenFolders.clear();
      _hiddenFolders.addAll(hidden);
      _applyFilterAndSort();
    });
    if (removedAny) {
      unawaited(_startScan(silent: true));
    }
  }

  Future<void> _hideFolder(String folderPath) async {
    final folderName = folderDisplayName(folderPath);

    _refresh(() {
      _hiddenFolders.add(folderPath);
      _selectedFilePaths.removeWhere(
        (path) => _allFiles.any(
          (f) => f.path == path && _folderKeyForFile(f) == folderPath,
        ),
      );
      if (_selectedFilePaths.isEmpty) {
        _isSelectionMode = false;
      }
      _applyFilterAndSort();
    });
    await _scannerService.setFolderHidden(folderPath, true);

    if (!mounted) return;
    AppToast.show(
      context,
      'Hidden "$folderName"',
      icon: Icons.visibility_off_outlined,
      duration: const Duration(seconds: 4),
      actionLabel: 'Undo',
      onAction: () => _unhideFolder(folderPath),
    );
  }

  Future<void> _unhideFolder(String folderPath) async {
    _refresh(() {
      _hiddenFolders.remove(folderPath);
      _applyFilterAndSort();
    });
    await _scannerService.setFolderHidden(folderPath, false);
  }

  Future<void> _unhideAllFolders() async {
    _refresh(() {
      _hiddenFolders.clear();
      _applyFilterAndSort();
    });
    await _scannerService.clearHiddenFolders();
  }

  void _showFolderContextMenu(String folderPath, List<PdfFileInfo> files) {
    showFolderContextMenu(
      context,
      folderName: folderDisplayName(folderPath),
      folderPath: folderPath,
      fileCount: files.length,
      isCollapsed: _collapsedFolders.contains(folderPath),
      onToggleCollapse: () => _toggleFolderCollapse(folderPath),
      onHideFolder: () => _hideFolder(folderPath),
    );
  }
}
