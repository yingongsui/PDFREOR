import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:pdfrx/pdfrx.dart' as pdfrx;
import '../../controllers/drawing_controller.dart';
import '../../models/editor_models.dart';
import '../../models/pdf_file_info.dart';
import '../../services/annotation_persistence_codec.dart';
import '../../services/editor_settings_service.dart';
import '../../services/pdf_export_service.dart';
import '../../services/pdf_system_font_service.dart';
import '../../services/pdf_tab_manager.dart';
import '../../services/pdf_thumbnail_service.dart';
import '../../services/platform_bridge.dart';
import '../../services/reading_progress_service.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/pass_through_stack.dart';
import '../../widgets/pdf_annotation_property_bar.dart';
import '../../widgets/pdf_editor_canvas.dart';
import '../../widgets/pdf_fast_scrollbar.dart';
import '../../widgets/pdf_find_bar.dart';
import '../../widgets/pdf_floating_toolbar.dart';
import '../../widgets/pdf_page_manager_dialog.dart';
import 'pdf_viewer_delegates.dart';

part 'pdf_tab_content_sync.dart';
part 'pdf_tab_content_actions.dart';
part 'pdf_tab_content_menus.dart';
part 'pdf_tab_content_build.dart';

class PdfTabContent extends StatefulWidget {
  final PdfFileInfo file;
  final bool isActive;
  final VoidCallback? onDirtyChanged;
  final void Function(int currentPage, int totalPages)? onPageInfoChanged;
  final VoidCallback? onFindVisibilityChanged;
  final VoidCallback? onOutlineChanged;

  const PdfTabContent({
    super.key,
    required this.file,
    this.isActive = true,
    this.onDirtyChanged,
    this.onPageInfoChanged,
    this.onFindVisibilityChanged,
    this.onOutlineChanged,
  });

  @override
  State<PdfTabContent> createState() => PdfTabContentState();
}

class PdfTabContentState extends State<PdfTabContent> {
  static pdfrx.PdfPageLayout _layoutVerticalPages(
    List<pdfrx.PdfPage> pages,
    pdfrx.PdfViewerParams params,
  ) {
    if (pages.isEmpty) {
      return pdfrx.PdfPageLayout(
        pageLayouts: const [],
        documentSize: Size.zero,
      );
    }
    double maxWidth = 0.0;
    for (final p in pages) {
      if (p.width > maxWidth) {
        maxWidth = p.width;
      }
    }
    final gap = math.max(1.0, maxWidth * 0.0065);
    final layouts = <Rect>[];
    double y = 0.0;
    for (int i = 0; i < pages.length; i++) {
      final p = pages[i];
      final left = (maxWidth - p.width) / 2.0;
      layouts.add(Rect.fromLTWH(left, y, p.width, p.height));
      y += p.height;
      if (i < pages.length - 1) {
        y += gap;
      }
    }
    return pdfrx.PdfPageLayout(
      pageLayouts: layouts,
      documentSize: Size(maxWidth, y),
    );
  }

  /// Computes the initial top-left document offset and zoom level so the viewer
  /// opens immediately at [savedZoom] (if present) or fits [pageLayout]'s width,
  /// horizontally centered on [pageLayout].
  @visibleForTesting
  static ({Offset documentOffset, double zoom}) computeInitialViewportTarget({
    required Rect pageLayout,
    required double viewWidth,
    required double? savedZoom,
    double minScale = 0.2,
    double maxScale = 8.0,
  }) {
    final double targetZoom;
    if (savedZoom != null && savedZoom >= minScale) {
      targetZoom = savedZoom.clamp(minScale, maxScale);
    } else {
      final rawFitPageWidth = pageLayout.width > 0 ? viewWidth / pageLayout.width : 1.0;
      targetZoom = rawFitPageWidth.clamp(minScale, maxScale);
    }
    final viewportDocWidth = viewWidth / targetZoom;
    final dx = pageLayout.center.dx - viewportDocWidth / 2.0;
    return (
      documentOffset: Offset(dx, pageLayout.top),
      zoom: targetZoom,
    );
  }


  @visibleForTesting
  static double? computeWheelZoomTarget({
    required double currentZoom,
    required Offset scrollDelta,
    double minScale = 0.2,
    double maxScale = 8.0,
  }) {
    final delta = scrollDelta.dx + scrollDelta.dy;
    if (delta == 0) {
      return null;
    }
    final zoomFactor = -delta / 120.0;
    final scaleFactor = math.pow(1.2, zoomFactor).toDouble();
    final newZoom = (currentZoom * scaleFactor).clamp(minScale, maxScale);
    if ((newZoom - currentZoom).abs() < 0.0001) {
      return null;
    }
    return newZoom;
  }

  late final pdfrx.PdfViewerController _pdfViewerController;
  late final TransformationController _transformationController;
  final GlobalKey<PdfFastScrollbarState> _fastScrollbarKey = GlobalKey<PdfFastScrollbarState>();
  int? _edgeTapPointerId;
  Offset? _edgeTapDownPos;
  Duration? _edgeTapDownTime;
  late DrawingController _drawingController;
  late File _pdfFile;
  pdfrx.PdfDocumentRef? _documentRef;
  int _reloadGeneration = 0;
  int _initGeneration = 0;
  bool _sessionEditableMode = false;
  bool _useInMemoryCleanBaseRef = false;
  PersistedAnnotationsBundle? _pendingRestoredBundle;

  double? _baseNormalizedWidth;
  double _docToCanvasScale = 1.0;

  bool _isLoading = true;
  String? _errorMessage;
  Timer? _loadingWatchdogTimer;
  Uint8List? _originalBaseBytes;
  bool _isSaving = false;

  // Document text search (Find) state
  pdfrx.PdfTextSearcher? _textSearcher;
  bool _isFindBarVisible = false;
  bool _findMatchCase = false;
  String _findQuery = '';
  final TextEditingController _findTextController = TextEditingController();
  final FocusNode _findFocusNode = FocusNode();
  late final List<pdfrx.PdfViewerPagePaintCallback> _pagePaintCallbacks = [
    _paintSearchMatches,
  ];

  bool _lastCanUndo = false;
  bool _lastCanRedo = false;
  bool _lastNotifiedDirty = false;
  int _initialPageNumber = 1;
  bool _isDocumentLoaded = false;
  int _currentPage = 1;
  int _pagesCount = 1;
  List<pdfrx.PdfOutlineNode> _outlineNodes = const [];
  bool? _cachedHasOutline;

  int get currentPage => _currentPage;
  int get pagesCount => _pagesCount;
  List<pdfrx.PdfOutlineNode> get outlineNodes => _outlineNodes;
  bool get hasOutline => _outlineNodes.isNotEmpty || (_cachedHasOutline ?? false);

  void jumpToPage(int pageNumber) => _jumpToPage(pageNumber);

  Future<void> goToOutlineNode(pdfrx.PdfOutlineNode node) async {
    final dest = node.dest;
    if (dest == null || !_pdfViewerController.isReady) return;
    await _pdfViewerController.goToDest(dest);
    if (dest.pageNumber >= 1 && dest.pageNumber <= _pagesCount) {
      ReadingProgressService.instance.saveLastPage(widget.file.path, dest.pageNumber);
      widget.onPageInfoChanged?.call(dest.pageNumber, _pagesCount);
    }
  }

  bool get isFindBarVisible => _isFindBarVisible;

  void openFindBar() {
    if (!_isFindBarVisible) {
      setState(() {
        _isFindBarVisible = true;
      });
      widget.onFindVisibilityChanged?.call();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _findFocusNode.requestFocus();
      if (_findTextController.text.isNotEmpty) {
        _findTextController.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _findTextController.text.length,
        );
      }
    });
  }

  void toggleFindBar() {
    if (_isFindBarVisible) {
      closeFindBar();
    } else {
      openFindBar();
    }
  }

  void closeFindBar() {
    if (!_isFindBarVisible && _findQuery.isEmpty) return;
    _textSearcher?.resetTextSearch();
    setState(() {
      _isFindBarVisible = false;
    });
    widget.onFindVisibilityChanged?.call();
  }

  Future<void> saveFromShortcut() => _saveToOriginalFile(showFeedback: true);

  void undoFromShortcut() {
    if (_drawingController.canUndo) {
      _drawingController.undo();
    }
  }

  void redoFromShortcut() {
    if (_drawingController.canRedo) {
      _drawingController.redo();
    }
  }

  bool get hasSelectedPdfText =>
      _pdfViewerController.isReady &&
      _pdfViewerController.textSelectionDelegate.hasSelectedText;

  Future<bool> copySelectionFromShortcut() async {
    if (!hasSelectedPdfText) {
      return false;
    }
    final copied = await _pdfViewerController.textSelectionDelegate.copyTextSelection();
    if (copied && mounted) {
      _showViewerSnackBar('Copied to clipboard');
    }
    return copied;
  }

  Future<void> pasteFromShortcut() async {
    Offset canvasDocPos = const Offset(100, 100);
    if (_pdfViewerController.isReady && _canvasSize.width > 0 && _canvasSize.height > 0) {
      final centerLocal = Offset(_canvasSize.width * 0.5, _canvasSize.height * 0.5);
      final pdfrxDocPos = _pdfViewerController.localToDocument(centerLocal);
      final k = _docToCanvasScale > 0 ? _docToCanvasScale : 1.0;
      canvasDocPos = Offset(
        math.max(16.0, pdfrxDocPos.dx / k - 80.0),
        math.max(16.0, pdfrxDocPos.dy / k - 30.0),
      );
    }
    await _handlePaste(canvasDocPos);
  }

  bool deleteSelectedAnnotationFromShortcut() {
    if (_selectedImageId != null) {
      final id = _selectedImageId!;
      _selectedImageId = null;
      _drawingController.deleteImage(id);
      return true;
    }
    if (_selectedShapeId != null) {
      final id = _selectedShapeId!;
      _selectedShapeId = null;
      _drawingController.deleteDrawnShape(id);
      return true;
    }
    if (_selectedStrokeId != null) {
      final id = _selectedStrokeId!;
      _selectedStrokeId = null;
      _drawingController.deleteStroke(id);
      return true;
    }
    if (_selectedTextAnnotationId != null) {
      final id = _selectedTextAnnotationId!;
      _selectedTextAnnotationId = null;
      _drawingController.deleteTextAnnotation(id);
      return true;
    }
    return false;
  }

  BuildContext? _contextMenuDialogContext;

  // Editor states
  EditorTool _activeTool = EditorTool.select;
  bool _isPointerButtonPressed = false;
  String? _editingTextBoxId;
  ShapeType? _oneShotShape;
  bool _hasActiveTextSelection = false;

  String? _selectedTextAnnotationId;
  String? _selectedShapeId;
  String? _selectedStrokeId;
  String? _selectedImageId;
  final List<Rect> _pageDocBounds = [];
  List<Size> _pdfPageSizes = const [];
  final ValueNotifier<Rect?> _textSelectionLocalRectNotifier = ValueNotifier<Rect?>(null);
  Rect? _selectedUnionPdfrxDocRect;
  Map<int, List<Rect>> _selectedPageDocRects = const {};
  String? _selectedText;
  bool _isDraggingSelectionHandle = false;
  int _selectionSyncSerial = 0;
  double _lastReportedZoom = -1.0;
  Timer? _zoomSaveDebounceTimer;
  bool _isMetaZoomModifierPressed = false;

  static bool get _isPrimaryZoomModifierDown => Platform.isMacOS
      ? HardwareKeyboard.instance.isMetaPressed
      : HardwareKeyboard.instance.isControlPressed;

  void _syncMetaZoomModifierState() {
    if (!mounted) return;
    final pressed = _isPrimaryZoomModifierDown;
    if (_isMetaZoomModifierPressed != pressed) {
      setState(() {
        _isMetaZoomModifierPressed = pressed;
      });
    }
  }

  bool _handleGlobalModifierKeyEvent(KeyEvent event) {
    _syncMetaZoomModifierState();
    return false;
  }

  void _handleDesktopPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) {
      return;
    }
    _syncMetaZoomModifierState();
    if (!_pdfViewerController.isReady ||
        _oneShotShape != null ||
        !_isPrimaryZoomModifierDown) {
      return;
    }
    final newZoom = computeWheelZoomTarget(
      currentZoom: _pdfViewerController.currentZoom,
      scrollDelta: event.scrollDelta,
      minScale: _pdfViewerController.minScale,
      maxScale: _pdfViewerController.maxScale,
    );
    if (newZoom == null) {
      return;
    }
    final localPos = _pdfViewerController.globalToLocal(event.position) ?? event.localPosition;
    _pdfViewerController.zoomOnLocalPosition(
      localPosition: localPos,
      newZoom: newZoom,
      duration: Duration.zero,
    );
  }

  bool get _isEraserActive =>
      _activeTool == EditorTool.eraser || _isPointerButtonPressed;

  bool get _shouldEnableTextSelection =>
      _oneShotShape == null && _activeTool == EditorTool.select;

  bool get _shouldAllowViewerPan => _shouldEnableTextSelection;

  bool get _hasUnsavedChanges {
    final hasPageChanges = _deletedZeroIndexedPages.isNotEmpty || _addedPagesCount > 0;
    if (hasPageChanges) return true;
    return _drawingController.hasUnsavedChanges;
  }

  ShapeType _activeShape = ShapeType.rectangle;
  Color _activeColor = const Color(0xFF212121);
  Color _highlightColor = const Color(0xFFFFEB3B);
  Color _underlineColor = const Color(0xFFF44336);
  double _activeStrokeWidth = 3.0;
  double _activeFontSize = 16.0;
  Offset _toolbarPosition = const Offset(12, 100);
  bool _toolbarCollapsed = false;
  AppFontFamily _textBoxFont = AppFontFamily.sansSerif;

  void _applyEditorSettings(EditorSettings s) {
    _activeColor = s.activeColor;
    _highlightColor = s.highlightColor;
    _underlineColor = s.underlineColor;
    _activeStrokeWidth = s.activeStrokeWidth;
    _activeShape = s.activeShape;
    _toolbarPosition = Offset(s.toolbarPositionX, s.toolbarPositionY);
    _toolbarCollapsed = s.toolbarCollapsed;
    _textBoxFont = s.textBoxFont;
  }

  void _onExternalSettingsChanged() {
    if (!mounted) return;
    final s = EditorSettingsService.settingsNotifier.value;
    if (_textBoxFont != s.textBoxFont ||
        _activeColor != s.activeColor ||
        _highlightColor != s.highlightColor ||
        _underlineColor != s.underlineColor ||
        _activeStrokeWidth != s.activeStrokeWidth ||
        _activeShape != s.activeShape ||
        _toolbarCollapsed != s.toolbarCollapsed) {
      setState(() {
        _applyEditorSettings(s);
      });
    } else {
      _toolbarPosition = Offset(s.toolbarPositionX, s.toolbarPositionY);
    }
  }

  void _saveSettings() {
    EditorSettingsService.saveSettings(
      EditorSettingsService.settingsNotifier.value.copyWith(
        activeColor: _activeColor,
        highlightColor: _highlightColor,
        underlineColor: _underlineColor,
        activeStrokeWidth: _activeStrokeWidth,
        activeShape: _activeShape,
        toolbarPositionX: _toolbarPosition.dx,
        toolbarPositionY: _toolbarPosition.dy,
        toolbarCollapsed: _toolbarCollapsed,
        textBoxFont: _textBoxFont,
      ),
    );
  }

  // Pending page manager operations
  List<int> _deletedZeroIndexedPages = [];
  int _addedPagesCount = 0;
  Size _canvasSize = Size.zero;

  @override
  void initState() {
    super.initState();
    _pdfFile = File(widget.file.path);
    if (!_pdfFile.existsSync()) {
      _errorMessage = 'File does not exist: ${widget.file.path}';
      _isLoading = false;
    } else {
      _beginInitialDocumentOpen();
    }
    _pdfViewerController = pdfrx.PdfViewerController();
    _transformationController = TransformationController();
    _pdfViewerController.addListener(_onPdfMatrixChanged);
    _initialPageNumber = ReadingProgressService.instance.getLastPage(widget.file.path);
    _cachedHasOutline = ReadingProgressService.instance.getHasOutline(widget.file.path);
    _currentPage = _initialPageNumber;
    _pagesCount = math.max(1, _initialPageNumber);
    _drawingController = DrawingController();
    _drawingController.addListener(_onDrawingControllerChanged);
    _applyEditorSettings(EditorSettingsService.settingsNotifier.value);
    EditorSettingsService.settingsNotifier.addListener(_onExternalSettingsChanged);
    _isMetaZoomModifierPressed = _isPrimaryZoomModifierDown;
    HardwareKeyboard.instance.addHandler(_handleGlobalModifierKeyEvent);
  }

  @override
  void didUpdateWidget(covariant PdfTabContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file.path != widget.file.path) {
      _pdfFile = File(widget.file.path);
      _reloadGeneration++;
      _baseNormalizedWidth = null;
      _originalBaseBytes = null;
      _disposeTextSearcher();
      _isFindBarVisible = false;
      _findQuery = '';
      _findTextController.clear();
      _pendingRestoredBundle = null;
      _useInMemoryCleanBaseRef = false;
      _documentRef = null;
      _isDocumentLoaded = false;
      _outlineNodes = const [];
      _cachedHasOutline = ReadingProgressService.instance.getHasOutline(widget.file.path);
      _errorMessage = null;
      _isLoading = true;
      _beginInitialDocumentOpen();
    }
  }

  @override
  void dispose() {
    if (_zoomSaveDebounceTimer?.isActive == true && _lastReportedZoom >= 0.2) {
      ReadingProgressService.instance.saveLastZoom(
        widget.file.path,
        _lastReportedZoom,
        immediate: true,
      );
    }
    _zoomSaveDebounceTimer?.cancel();
    ReadingProgressService.instance.flush().ignore();
    _originalBaseBytes = null;
    _disposeTextSearcher();
    _findTextController.dispose();
    _findFocusNode.dispose();
    _loadingWatchdogTimer?.cancel();
    HardwareKeyboard.instance.removeHandler(_handleGlobalModifierKeyEvent);
    EditorSettingsService.settingsNotifier.removeListener(_onExternalSettingsChanged);
    _pdfViewerController.removeListener(_onPdfMatrixChanged);
    _textSelectionLocalRectNotifier.dispose();
    _transformationController.dispose();
    _drawingController.removeListener(_onDrawingControllerChanged);
    _drawingController.dispose();
    super.dispose();
  }


  void _refresh([VoidCallback? fn]) {
    if (mounted) {
      setState(fn ?? () {});
    }
  }

  bool get hasUnsavedChanges => _hasUnsavedChanges;

  Future<bool> promptSaveIfDirty() => _promptSaveIfDirty();

  bool handleBackPress() {
    if (_oneShotShape != null) {
      setState(() => _oneShotShape = null);
      return true;
    }
    if (_isFindBarVisible) {
      closeFindBar();
      return true;
    }
    if (_selectedTextAnnotationId != null) {
      setState(() => _selectedTextAnnotationId = null);
      return true;
    }
    if (_textSelectionLocalRectNotifier.value != null) {
      _clearPdfTextSelection();
      return true;
    }
    if (_selectedShapeId != null) {
      setState(() => _selectedShapeId = null);
      return true;
    }
    if (_selectedStrokeId != null) {
      setState(() => _selectedStrokeId = null);
      return true;
    }
    if (_selectedImageId != null) {
      setState(() => _selectedImageId = null);
      return true;
    }
    if (_editingTextBoxId != null) {
      setState(() => _editingTextBoxId = null);
      return true;
    }
    if (_hasActiveTextSelection) {
      _clearPdfTextSelection();
      return true;
    }
    final route = ModalRoute.of(context);
    if (route != null && route.willHandlePopInternally) {
      route.didPop(null);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => _buildTabContent(context);
}
