import 'dart:async';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';
import '../models/pdf_file_info.dart';
import '../services/pdf_scanner_service.dart';
import '../services/pdf_tab_manager.dart';
import '../services/pdf_thumbnail_service.dart';
import '../services/reading_progress_service.dart';
import '../widgets/app_snackbar.dart';
import '../widgets/pdf_list_tile.dart';
import '../widgets/pdf_thumbnail_card.dart';
import 'home/home_dialogs.dart';
import 'home/home_models.dart';
import 'home/home_sort_sheet.dart';
import 'pdf_viewer_screen.dart';
import 'settings_screen.dart';

part 'home/home_screen_actions.dart';
part 'home/home_screen_appbar.dart';
part 'home/home_screen_views.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const _intentChannel = MethodChannel('com.yin.pdfreor/intent');

  final PdfScannerService _scannerService = PdfScannerService.instance;

  List<PdfFileInfo> _allFiles = [];
  List<PdfFileInfo> _filteredFiles = [];
  List<MapEntry<String, List<PdfFileInfo>>>? _cachedGroupedEntries;

  bool _isLoading = false;
  bool _isScanInFlight = false;
  bool _rescanPending = false;
  bool _hasPermission = true;
  String _scanStatusText = '';
  bool _isViewerRouteOpen = false;

  PdfViewMode _viewMode = PdfViewMode.thumbnail;
  SortType _sortType = SortType.dateDesc;
  FolderSortType _folderSortType = FolderSortType.nameAsc;

  final Set<String> _collapsedFolders = {};
  final Set<String> _hiddenFolders = {};
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounceTimer;
  List<PdfFileInfo> _clipboardFiles = [];
  bool _isCutMode = false;
  bool _isSelectionMode = false;
  final Set<String> _selectedFilePaths = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bootstrapAndScan();
    PdfTabManager.instance.addListener(_onTabStateChanged);
    _intentChannel.setMethodCallHandler(_handleIntentChannelCall);
    _intentChannel.invokeMethod<String>('consumeInitialPdfPath').then((path) {
      if (path != null && path.isNotEmpty && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openExternalIntentPdf(path);
        });
      }
    }).catchError((_) {});
  }

  Future<void> _bootstrapAndScan() async {
    await _loadPreferences();
    if (!mounted) return;
    await _checkPermissionAndScan();
  }

  Future<void> _handleIntentChannelCall(MethodCall call) async {
    if (!mounted) return;
    if (call.method == 'onOpenExternalPdf') {
      final path = call.arguments as String?;
      if (path != null && path.isNotEmpty) {
        _openExternalIntentPdf(path);
      }
    }
  }

  Future<void> _openExternalIntentPdf(String path) async {
    final ioFile = File(path);
    if (!await ioFile.exists()) return;
    try {
      final info = PdfFileInfo.fromFile(ioFile);
      await _scannerService.addImportedFilePaths([path]);
      if (mounted) {
        setState(() {
          if (!_allFiles.any((f) => f.path == path)) {
            _allFiles.insert(0, info);
          }
          _applyFilterAndSort();
        });
        _scannerService.saveCachedFiles(_allFiles).ignore();
      }
      if (_isViewerRouteOpen) {
        PdfTabManager.instance.openTab(info);
      } else if (mounted) {
        _openPdfViewer(info);
      }
    } catch (_) {}
  }

  Future<void> _loadPreferences() async {
    try {
      final bootstrap = await _scannerService.loadLibraryBootstrap();

      final fSort =
          FolderSortType.values.asNameMap()[bootstrap.folderSort] ?? FolderSortType.nameAsc;
      final sSort = SortType.values.asNameMap()[bootstrap.fileSort] ?? SortType.dateDesc;

      if (mounted) {
        setState(() {
          _collapsedFolders
            ..clear()
            ..addAll(bootstrap.collapsedFolders);
          _hiddenFolders
            ..clear()
            ..addAll(bootstrap.hiddenFolders);
          _folderSortType = fSort;
          _sortType = sSort;
          if (_allFiles.isEmpty && bootstrap.cachedFiles.isNotEmpty) {
            _allFiles = bootstrap.cachedFiles;
          }
          _applyFilterAndSort();
        });
      }
    } catch (_) {}
  }

  void _onTabStateChanged() {
    if (!mounted || _isViewerRouteOpen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isViewerRouteOpen) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_hasPermission) {
      _checkPermissionAndScan();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchDebounceTimer?.cancel();
    _intentChannel.setMethodCallHandler(null);
    PdfTabManager.instance.removeListener(_onTabStateChanged);
    _searchController.dispose();
    super.dispose();
  }


  void _refresh([VoidCallback? fn]) {
    if (mounted) {
      setState(fn ?? () {});
    }
  }

  void _closeSearch() {
    _searchDebounceTimer?.cancel();
    _refresh(() {
      _isSearching = false;
      _searchController.clear();
      _applyFilterAndSort();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return PopScope(
      canPop: !_isSelectionMode && !_isSearching,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_isSelectionMode) {
          _exitSelectionMode();
        } else if (_isSearching) {
          _closeSearch();
        }
      },
      child: Scaffold(
        appBar: _buildHomeAppBar(theme),
      body: Stack(
        children: [
          Column(
            children: [
              // Permission Alert Banner (if not granted)
              if (!_hasPermission)
                MaterialBanner(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  backgroundColor: theme.colorScheme.errorContainer,
                  leading: Icon(Icons.warning_amber_rounded, color: theme.colorScheme.onErrorContainer),
                  content: Text(
                    'Storage permission not granted. Some PDF files may not be discovered automatically.',
                    style: TextStyle(color: theme.colorScheme.onErrorContainer, fontSize: 13),
                  ),
                  actions: [
                    TextButton(
                      onPressed: _importFiles,
                      child: const Text('Pick Files'),
                    ),
                    FilledButton(
                      onPressed: _requestPermissionManually,
                      child: const Text('Grant Permission'),
                    ),
                  ],
                ),

              // Open Tabs Banner
              if (PdfTabManager.instance.tabCount > 0)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          theme.colorScheme.primary.withValues(alpha: 0.14),
                          theme.colorScheme.primaryContainer.withValues(alpha: 0.72),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: theme.colorScheme.primary.withValues(alpha: 0.32),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: theme.colorScheme.primary.withValues(alpha: 0.10),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(18),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () {
                          final active = PdfTabManager.instance.activeFile;
                          if (active != null) {
                            _openPdfViewer(active);
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary,
                                  borderRadius: BorderRadius.circular(13),
                                  boxShadow: [
                                    BoxShadow(
                                      color: theme.colorScheme.primary.withValues(alpha: 0.30),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  Icons.menu_book_rounded,
                                  color: theme.colorScheme.onPrimary,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          PdfTabManager.instance.tabCount == 1
                                              ? '1 Open Tab'
                                              : '${PdfTabManager.instance.tabCount} Open Tabs',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14.5,
                                            letterSpacing: -0.1,
                                            color: theme.colorScheme.onSurface,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: theme.colorScheme.primary.withValues(alpha: 0.16),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            'ACTIVE',
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.4,
                                              color: theme.colorScheme.primary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      PdfTabManager.instance.openTabs.map((t) => t.name).join(' • '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              FilledButton(
                                onPressed: () {
                                  final active = PdfTabManager.instance.activeFile;
                                  if (active != null) {
                                    _openPdfViewer(active);
                                  }
                                },
                                style: FilledButton.styleFrom(
                                  elevation: 0,
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: const Text(
                                  'Resume',
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              // Main Content
              Expanded(
                child: Column(
                  children: [
                    if (_sortedGroupedEntries.isNotEmpty)
                      _buildFoldersHeaderBar(_sortedGroupedEntries, theme),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _startScan,
                        child: _buildBody(theme),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Floating Progress Pill at bottom during scanning / refresh
          if (_isLoading && _allFiles.isNotEmpty)
            Positioned(
              left: 16,
              right: 16,
              bottom: 84,
              child: Center(
                child: Material(
                  elevation: 0,
                  color: theme.colorScheme.surface.withValues(
                    alpha: theme.brightness == Brightness.dark ? 0.94 : 0.97,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(26),
                    side: BorderSide(
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: theme.brightness == Brightness.dark ? 0.45 : 0.65,
                      ),
                      width: 1.0,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.0,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Flexible(
                          child: Text(
                            _scanStatusText,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: _isSelectionMode
          ? null
          : FloatingActionButton.extended(
              onPressed: _showAddOptions,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add PDF'),
            ),
      ),
    );
  }

}
