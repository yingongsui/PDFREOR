import 'dart:collection';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../models/editor_models.dart';

enum _UndoActionType {
  addStroke,
  addShape,
  addTextBox,
  addImage,
  addTextAnnotation,
  removeStroke,
  removeShape,
  removeTextBox,
  removeImage,
  removeTextAnnotation,
  modifyShape,
  modifyImage,
  modifyTextBoxLayout,
  modifyStrokeMove,
}

class _StrokeMoveChange {
  final DrawingStroke stroke;
  final Offset delta;

  const _StrokeMoveChange(this.stroke, this.delta);
}

class _RemovedEntry {
  final int index;
  final dynamic item;

  const _RemovedEntry(this.index, this.item);
}

class _ShapeChange {
  final DrawnShape shape;
  Offset oldStart;
  Offset oldEnd;
  Offset newStart;
  Offset newEnd;

  _ShapeChange(this.shape, this.oldStart, this.oldEnd, this.newStart, this.newEnd);
}

class _ImageChange {
  final DrawnImage image;
  Offset oldPosition;
  double oldWidth;
  double oldHeight;
  Offset newPosition;
  double newWidth;
  double newHeight;

  _ImageChange(
    this.image,
    this.oldPosition,
    this.oldWidth,
    this.oldHeight,
    this.newPosition,
    this.newWidth,
    this.newHeight,
  );
}

class _TextBoxLayoutChange {
  final DrawnTextBox textBox;
  Offset oldPosition;
  double? oldWidth;
  Offset newPosition;
  double? newWidth;

  _TextBoxLayoutChange(
    this.textBox,
    this.oldPosition,
    this.oldWidth,
    this.newPosition,
    this.newWidth,
  );
}

class _LayerNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

class _UndoAction {
  final _UndoActionType type;
  final dynamic data;

  _UndoAction(this.type, this.data);
}

typedef _StrokeSnap = ({
  String id,
  int page,
  int colorArgb,
  double strokeWidth,
  int pointCount,
  Offset firstOffset,
});

typedef _ShapeSnap = ({
  String id,
  ShapeType type,
  int page,
  int colorArgb,
  double strokeWidth,
  Offset start,
  Offset end,
});

typedef _TextBoxSnap = ({
  String id,
  int page,
  bool isLatex,
  int colorArgb,
  double fontSize,
  double? width,
  Offset position,
  String text,
});

typedef _ImageSnap = ({
  String id,
  int page,
  Offset position,
  double width,
  double height,
  int byteLength,
});

typedef _TextAnnotationSnap = ({
  String id,
  TextAnnotationType type,
  int page,
  int colorArgb,
  int rectCount,
});

class DrawingController extends ChangeNotifier {
  static const int _maxUndoHistory = 120;
  static const int _maxRetainedDeletedImageBytes = 32 * 1024 * 1024; // 32 MB
  static const double _minStrokePointDistanceSq = 0.1225; // ~0.35 doc px

  final List<DrawingStroke> _strokes = [];
  final List<DrawnShape> _shapes = [];
  final List<DrawnTextBox> _textBoxes = [];
  final List<DrawnImage> _images = [];
  final List<DrawnTextAnnotation> _textAnnotations = [];
  final ListQueue<_UndoAction> _undoHistory = ListQueue<_UndoAction>();
  final ListQueue<_UndoAction> _redoHistory = ListQueue<_UndoAction>();

  final _LayerNotifier _savedLayerNotifier = _LayerNotifier();
  final _LayerNotifier _activeLayerNotifier = _LayerNotifier();
  int _savedLayerRevision = 0;
  final Map<int, int> _savedPageRevisions = {};

  /// Repaint listenable exclusively for committed strokes and text annotations.
  Listenable get savedLayerListenable => _savedLayerNotifier;

  /// Monotonic revision counter for committed strokes and text annotations.
  int get savedLayerRevision => _savedLayerRevision;

  /// Per-page revision map for incremental `SavedLayerPictureCache` updates.
  Map<int, int> get savedPageRevisions => UnmodifiableMapView(_savedPageRevisions);

  void _markSavedPageDirty(int pageNumber) {
    _savedPageRevisions[pageNumber] = ++_savedLayerRevision;
  }

  void _markAllSavedPagesDirty() {
    final rev = ++_savedLayerRevision;
    _savedPageRevisions.clear();
    for (final st in _strokes) {
      _savedPageRevisions[st.pageNumber] = rev;
    }
    for (final ta in _textAnnotations) {
      _savedPageRevisions[ta.pageNumber] = rev;
    }
  }

  /// Repaint listenable exclusively for high-frequency active stroke/shape previews.
  Listenable get activeLayerListenable => _activeLayerNotifier;

  // Active stroke / shape currently being drawn
  List<StrokePoint>? _activeStrokePoints;
  final List<StrokePathBatch> _activePathBatches = [];
  double? _activePathBaseWidth;
  double? _activeBucketWidth;
  Offset? _activeShapeStart;
  Offset? _activeShapeEnd;

  // Transient stroke drag state rendered on the active layer (zero Picture re-record)
  String? _draggingStrokeId;
  Offset _draggingStrokeOffset = Offset.zero;
  bool _isDirty = false;
  int _mutationVersion = 0;
  List<_StrokeSnap> _baselineStrokes = const [];
  List<_ShapeSnap> _baselineShapes = const [];
  List<_TextBoxSnap> _baselineTextBoxes = const [];
  List<_ImageSnap> _baselineImages = const [];
  List<_TextAnnotationSnap> _baselineTextAnnotations = const [];

  static bool _nearDouble(double a, double b) => (a - b).abs() <= 1e-6;

  static bool _nearNullableDouble(double? a, double? b) {
    if (a == null || b == null) return a == b;
    return _nearDouble(a, b);
  }

  static bool _nearOffset(Offset a, Offset b) =>
      _nearDouble(a.dx, b.dx) && _nearDouble(a.dy, b.dy);

  void _captureBaseline() {
    _baselineStrokes = [
      for (final s in _strokes)
        (
          id: s.id,
          page: s.pageNumber,
          colorArgb: s.color.toARGB32(),
          strokeWidth: s.strokeWidth,
          pointCount: s.points.length,
          firstOffset: s.points.isEmpty ? Offset.zero : s.points.first.offset,
        ),
    ];
    _baselineShapes = [
      for (final s in _shapes)
        (
          id: s.id,
          type: s.type,
          page: s.pageNumber,
          colorArgb: s.color.toARGB32(),
          strokeWidth: s.strokeWidth,
          start: s.start,
          end: s.end,
        ),
    ];
    _baselineTextBoxes = [
      for (final t in _textBoxes)
        (
          id: t.id,
          page: t.pageNumber,
          isLatex: t.isLatex,
          colorArgb: t.color.toARGB32(),
          fontSize: t.fontSize,
          width: t.width,
          position: t.position,
          text: t.text,
        ),
    ];
    _baselineImages = [
      for (final img in _images)
        (
          id: img.id,
          page: img.pageNumber,
          position: img.position,
          width: img.width,
          height: img.height,
          byteLength: img.imageBytes.length,
        ),
    ];
    _baselineTextAnnotations = [
      for (final a in _textAnnotations)
        (
          id: a.id,
          type: a.type,
          page: a.pageNumber,
          colorArgb: a.color.toARGB32(),
          rectCount: a.rects.length,
        ),
    ];
  }

  bool _matchesBaseline() {
    if (_strokes.length != _baselineStrokes.length ||
        _shapes.length != _baselineShapes.length ||
        _textBoxes.length != _baselineTextBoxes.length ||
        _images.length != _baselineImages.length ||
        _textAnnotations.length != _baselineTextAnnotations.length) {
      return false;
    }

    for (int i = _strokes.length - 1; i >= 0; i--) {
      final s = _strokes[i];
      final b = _baselineStrokes[i];
      final first = s.points.isEmpty ? Offset.zero : s.points.first.offset;
      if (s.id != b.id ||
          s.pageNumber != b.page ||
          s.color.toARGB32() != b.colorArgb ||
          !_nearDouble(s.strokeWidth, b.strokeWidth) ||
          s.points.length != b.pointCount ||
          !_nearOffset(first, b.firstOffset)) {
        return false;
      }
    }

    for (int i = _shapes.length - 1; i >= 0; i--) {
      final s = _shapes[i];
      final b = _baselineShapes[i];
      if (s.id != b.id ||
          s.type != b.type ||
          s.pageNumber != b.page ||
          s.color.toARGB32() != b.colorArgb ||
          !_nearDouble(s.strokeWidth, b.strokeWidth) ||
          !_nearOffset(s.start, b.start) ||
          !_nearOffset(s.end, b.end)) {
        return false;
      }
    }

    for (int i = _textBoxes.length - 1; i >= 0; i--) {
      final t = _textBoxes[i];
      final b = _baselineTextBoxes[i];
      if (t.id != b.id ||
          t.pageNumber != b.page ||
          t.isLatex != b.isLatex ||
          t.color.toARGB32() != b.colorArgb ||
          !_nearDouble(t.fontSize, b.fontSize) ||
          !_nearNullableDouble(t.width, b.width) ||
          !_nearOffset(t.position, b.position) ||
          t.text != b.text) {
        return false;
      }
    }

    for (int i = _images.length - 1; i >= 0; i--) {
      final img = _images[i];
      final b = _baselineImages[i];
      if (img.id != b.id ||
          img.pageNumber != b.page ||
          img.imageBytes.length != b.byteLength ||
          !_nearOffset(img.position, b.position) ||
          !_nearDouble(img.width, b.width) ||
          !_nearDouble(img.height, b.height)) {
        return false;
      }
    }

    for (int i = _textAnnotations.length - 1; i >= 0; i--) {
      final a = _textAnnotations[i];
      final b = _baselineTextAnnotations[i];
      if (a.id != b.id ||
          a.type != b.type ||
          a.pageNumber != b.page ||
          a.color.toARGB32() != b.colorArgb ||
          a.rects.length != b.rectCount) {
        return false;
      }
    }

    return true;
  }

  void _syncDirtyState() {
    _mutationVersion++;
    _isDirty = !_matchesBaseline();
  }

  late final UnmodifiableListView<DrawingStroke> _strokesView = UnmodifiableListView(_strokes);
  late final UnmodifiableListView<DrawnShape> _shapesView = UnmodifiableListView(_shapes);
  late final UnmodifiableListView<DrawnTextBox> _textBoxesView = UnmodifiableListView(_textBoxes);
  late final UnmodifiableListView<DrawnImage> _imagesView = UnmodifiableListView(_images);
  late final UnmodifiableListView<DrawnTextAnnotation> _textAnnotationsView =
      UnmodifiableListView(_textAnnotations);

  List<DrawingStroke> get strokes => _strokesView;
  List<DrawnShape> get shapes => _shapesView;
  List<DrawnTextBox> get textBoxes => _textBoxesView;
  List<DrawnImage> get images => _imagesView;
  List<DrawnTextAnnotation> get textAnnotations => _textAnnotationsView;

  T? _findById<T>(List<T> items, String? id, String Function(T) idOf) {
    if (id == null) return null;
    for (final item in items) {
      if (idOf(item) == id) return item;
    }
    return null;
  }

  DrawingStroke? findStrokeById(String? id) => _findById(_strokes, id, (s) => s.id);
  DrawnShape? findShapeById(String? id) => _findById(_shapes, id, (s) => s.id);
  DrawnImage? findImageById(String? id) => _findById(_images, id, (i) => i.id);
  DrawnTextBox? findTextBoxById(String? id) => _findById(_textBoxes, id, (t) => t.id);
  DrawnTextAnnotation? findTextAnnotationById(String? id) =>
      _findById(_textAnnotations, id, (ta) => ta.id);

  List<StrokePoint>? get activeStrokePoints => _activeStrokePoints;
  List<StrokePathBatch> get activeStrokeBatches => _activePathBatches;
  double? get activePathBaseWidth => _activePathBaseWidth;
  String? get draggingStrokeId => _draggingStrokeId;
  Offset get draggingStrokeOffset => _draggingStrokeOffset;
  Offset? get activeShapeStart => _activeShapeStart;
  Offset? get activeShapeEnd => _activeShapeEnd;

  bool get canUndo => _undoHistory.isNotEmpty;
  bool get canRedo => _redoHistory.isNotEmpty;
  bool get hasAnnotations =>
      _strokes.isNotEmpty ||
      _shapes.isNotEmpty ||
      _textBoxes.isNotEmpty ||
      _images.isNotEmpty ||
      _textAnnotations.isNotEmpty;
  bool get hasUnsavedChanges => _isDirty;
  int get mutationVersion => _mutationVersion;

  void _enforceDeletedImageMemoryCap(ListQueue<_UndoAction> queue) {
    final activeImageIds = {for (final img in _images) img.id};
    int totalBytes = 0;
    int removeImageCount = 0;
    for (final action in queue) {
      if (action.type == _UndoActionType.removeImage) {
        final entry = action.data as _RemovedEntry;
        final img = entry.item as DrawnImage;
        if (!activeImageIds.contains(img.id)) {
          totalBytes += img.imageBytes.lengthInBytes;
          removeImageCount++;
        }
      }
    }
    if (totalBytes <= _maxRetainedDeletedImageBytes || removeImageCount <= 1) {
      return;
    }
    final toRemove = <_UndoAction>[];
    final evictedImageIds = <String>{};
    for (final action in queue) {
      if (totalBytes <= _maxRetainedDeletedImageBytes || removeImageCount <= 1) {
        break;
      }
      if (action.type == _UndoActionType.removeImage) {
        final entry = action.data as _RemovedEntry;
        final img = entry.item as DrawnImage;
        if (!activeImageIds.contains(img.id)) {
          totalBytes -= img.imageBytes.lengthInBytes;
          removeImageCount--;
          toRemove.add(action);
          evictedImageIds.add(img.id);
        }
      }
    }
    if (evictedImageIds.isNotEmpty) {
      for (final action in queue) {
        if (action.type == _UndoActionType.addImage &&
            evictedImageIds.contains((action.data as DrawnImage).id)) {
          toRemove.add(action);
        }
      }
    }
    for (final action in toRemove) {
      queue.remove(action);
    }
  }

  void _pushUndo(_UndoAction action) {
    _redoHistory.clear();
    _undoHistory.add(action);
    if (_undoHistory.length > _maxUndoHistory) {
      _undoHistory.removeFirst();
    }
    if (action.type == _UndoActionType.removeImage) {
      _enforceDeletedImageMemoryCap(_undoHistory);
    }
  }

  void _notifyActiveOnly() {
    _activeLayerNotifier.notify();
  }

  void _notifySavedOnly() {
    _savedLayerNotifier.notify();
    notifyListeners();
  }

  void _notifyBothLayers() {
    _savedLayerNotifier.notify();
    _activeLayerNotifier.notify();
    notifyListeners();
  }

  @override
  void dispose() {
    _savedLayerNotifier.dispose();
    _activeLayerNotifier.dispose();
    super.dispose();
  }

  void markSaved() {
    _captureBaseline();
    _isDirty = false;
    notifyListeners();
  }

  // --- STROKE DRAWING ---

  void _resetActivePathBatches({double? baseWidth}) {
    _activePathBatches.clear();
    _activeBucketWidth = null;
    _activePathBaseWidth = baseWidth;
  }

  void startStroke(Offset point, double pressure, {double? strokeWidth}) {
    _activeShapeStart = null;
    _activeShapeEnd = null;
    _activeStrokePoints = [
      StrokePoint(offset: point, pressure: pressure > 0 ? pressure : 1.0),
    ];
    _resetActivePathBatches(baseWidth: strokeWidth);
    _notifyActiveOnly();
  }

  void addStrokePoint(Offset point, double pressure, {double? strokeWidth}) {
    final active = _activeStrokePoints;
    if (active == null) return;
    if (active.isNotEmpty &&
        (point - active.last.offset).distanceSquared < _minStrokePointDistanceSq) {
      return;
    }
    final nextPoint = StrokePoint(
      offset: point,
      pressure: pressure > 0 ? pressure : 1.0,
    );
    if (active.isNotEmpty) {
      final baseW = strokeWidth ?? _activePathBaseWidth;
      if (baseW != null) {
        if (_activePathBaseWidth != baseW) {
          _resetActivePathBatches(baseWidth: baseW);
          _activePathBatches.addAll(
            DrawingStroke.buildStrokePathBatches([...active, nextPoint], baseW),
          );
          if (_activePathBatches.isNotEmpty) {
            _activeBucketWidth = _activePathBatches.last.strokeWidth;
          }
        } else {
          final p1 = active.last;
          final bucketW = DrawingStroke.computeSegmentBucketWidth(p1, nextPoint, baseW);
          if (_activePathBatches.isEmpty || _activeBucketWidth != bucketW) {
            final path = Path()
              ..moveTo(p1.offset.dx, p1.offset.dy)
              ..lineTo(nextPoint.offset.dx, nextPoint.offset.dy);
            _activePathBatches.add(StrokePathBatch(bucketW, path));
            _activeBucketWidth = bucketW;
          } else {
            _activePathBatches.last.path.lineTo(nextPoint.offset.dx, nextPoint.offset.dy);
          }
        }
      }
    }
    active.add(nextPoint);
    _notifyActiveOnly();
  }

  void endStroke(Color color, double strokeWidth, int pageNumber) {
    if (_activeStrokePoints != null && _activeStrokePoints!.isNotEmpty) {
      final canReuseBatches =
          _activePathBaseWidth == strokeWidth && _activePathBatches.isNotEmpty;
      final stroke = DrawingStroke(
        points: List.from(_activeStrokePoints!),
        color: color,
        strokeWidth: strokeWidth,
        pageNumber: pageNumber,
        precomputedPathBatches: canReuseBatches ? List.of(_activePathBatches) : null,
      );
      _strokes.add(stroke);
      _markSavedPageDirty(pageNumber);
      _pushUndo(_UndoAction(_UndoActionType.addStroke, stroke));
      _syncDirtyState();
    }
    _activeStrokePoints = null;
    _resetActivePathBatches();
    _notifyBothLayers();
  }

  void cancelActiveStroke() {
    if (_activeStrokePoints != null) {
      _activeStrokePoints = null;
      _resetActivePathBatches();
      _notifyActiveOnly();
    }
  }

  // --- STROKE ERASER (Erases continuous stroke on touch) ---

  bool eraseAt(Offset point, [int? pageNumber, double radius = 22.0]) {
    bool erasedStrokes = false;
    bool erasedShapes = false;

    // 1. Check strokes in reverse (topmost first)
    for (int i = _strokes.length - 1; i >= 0; i--) {
      final stroke = _strokes[i];
      if (pageNumber != null && stroke.pageNumber != pageNumber) continue;

      if (_hitTestStroke(stroke, point, radius + stroke.strokeWidth / 2)) {
        if (_draggingStrokeId == stroke.id) {
          _draggingStrokeId = null;
          _draggingStrokeOffset = Offset.zero;
        }
        _pushUndo(_UndoAction(_UndoActionType.removeStroke, _RemovedEntry(i, stroke)));
        _strokes.removeAt(i);
        _markSavedPageDirty(stroke.pageNumber);
        erasedStrokes = true;
      }
    }

    // 2. Check shapes
    for (int i = _shapes.length - 1; i >= 0; i--) {
      final shape = _shapes[i];
      if (pageNumber != null && shape.pageNumber != pageNumber) continue;

      if (isPointNearShape(point, shape, radius + shape.strokeWidth / 2)) {
        _pushUndo(_UndoAction(_UndoActionType.removeShape, _RemovedEntry(i, shape)));
        _shapes.removeAt(i);
        erasedShapes = true;
      }
    }

    if (erasedStrokes || erasedShapes) {
      _syncDirtyState();
      if (erasedStrokes) {
        _savedLayerNotifier.notify();
      }
      notifyListeners();
    }
    return erasedStrokes || erasedShapes;
  }

  bool _hitTestStroke(DrawingStroke stroke, Offset point, double threshold) {
    if (stroke.points.isEmpty) return false;
    if (!stroke.getBounds().inflate(threshold).contains(point)) {
      return false;
    }
    final thresholdSq = threshold * threshold;
    if (stroke.points.length == 1) {
      return (stroke.points.first.offset - point).distanceSquared <= thresholdSq;
    }
    for (int i = 1; i < stroke.points.length; i++) {
      if (_distToSegmentSq(
            point,
            stroke.points[i - 1].offset,
            stroke.points[i].offset,
          ) <=
          thresholdSq) {
        return true;
      }
    }
    return false;
  }

  static bool isPointNearShape(Offset point, DrawnShape shape, [double threshold = 24.0]) {
    final rect = Rect.fromPoints(shape.start, shape.end);
    if (!rect.inflate(threshold).contains(point)) {
      return false;
    }
    switch (shape.type) {
      case ShapeType.rectangle:
        // Inside small rectangle or near perimeter
        if (rect.width < 100 && rect.height < 100 && rect.contains(point)) {
          return true;
        }
        final thresholdSq = threshold * threshold;
        final l1 = _distToSegmentSq(point, rect.topLeft, rect.topRight);
        final l2 = _distToSegmentSq(point, rect.topRight, rect.bottomRight);
        final l3 = _distToSegmentSq(point, rect.bottomRight, rect.bottomLeft);
        final l4 = _distToSegmentSq(point, rect.bottomLeft, rect.topLeft);
        return math.min(math.min(l1, l2), math.min(l3, l4)) <= thresholdSq;
      case ShapeType.roundedRectangle:
        final radius = roundedRectCornerRadius(rect);
        final halfW = rect.width * 0.5;
        final halfH = rect.height * 0.5;
        final center = rect.center;
        final qx = (point.dx - center.dx).abs() - (halfW - radius);
        final qy = (point.dy - center.dy).abs() - (halfH - radius);
        final outsideX = math.max(qx, 0.0);
        final outsideY = math.max(qy, 0.0);
        final outsideDist = math.sqrt(outsideX * outsideX + outsideY * outsideY);
        final insideDist = math.min(math.max(qx, qy), 0.0);
        final signedDist = outsideDist + insideDist - radius;
        if (rect.width < 100 && rect.height < 100 && signedDist <= threshold) {
          return true;
        }
        return signedDist.abs() <= threshold;
      case ShapeType.circle:
        final center = rect.center;
        final rx = rect.width / 2;
        final ry = rect.height / 2;
        final dx = (point.dx - center.dx).abs();
        final dy = (point.dy - center.dy).abs();
        final outerRx = math.max(rx + threshold, 1.0);
        final outerRy = math.max(ry + threshold, 1.0);
        final outerNorm = (dx * dx) / (outerRx * outerRx) + (dy * dy) / (outerRy * outerRy);
        if (outerNorm > 1.0) return false;
        if (rx < 50 && ry < 50) return true;
        if (rx <= threshold || ry <= threshold) return true;
        final innerRx = rx - threshold;
        final innerRy = ry - threshold;
        final innerNorm = (dx * dx) / (innerRx * innerRx) + (dy * dy) / (innerRy * innerRy);
        return innerNorm >= 1.0;
      case ShapeType.line:
      case ShapeType.arrow:
        return _distToSegmentSq(point, shape.start, shape.end) <= threshold * threshold;
    }
  }

  DrawnShape? hitTestShape(Offset point, [double threshold = 24.0]) {
    for (int i = _shapes.length - 1; i >= 0; i--) {
      final shape = _shapes[i];
      if (isPointNearShape(point, shape, threshold)) {
        return shape;
      }
    }
    return null;
  }

  DrawingStroke? hitTestStroke(Offset point, [double threshold = 20.0]) {
    for (int i = _strokes.length - 1; i >= 0; i--) {
      final stroke = _strokes[i];
      if (_hitTestStroke(stroke, point, threshold + stroke.strokeWidth / 2)) {
        return stroke;
      }
    }
    return null;
  }

  void updateStroke(DrawingStroke stroke) {
    stroke.invalidateBounds();
    _markSavedPageDirty(stroke.pageNumber);
    _syncDirtyState();
    _notifySavedOnly();
  }

  void beginStrokeDrag(String strokeId) {
    final stroke = findStrokeById(strokeId);
    if (stroke == null) return;
    if (_draggingStrokeId == strokeId && _draggingStrokeOffset == Offset.zero) {
      return;
    }
    _draggingStrokeId = strokeId;
    _draggingStrokeOffset = Offset.zero;
    _markSavedPageDirty(stroke.pageNumber);
    _notifyBothLayers();
  }

  void updateStrokeDrag(Offset totalDelta) {
    if (_draggingStrokeId == null) return;
    if (_draggingStrokeOffset == totalDelta) return;
    _draggingStrokeOffset = totalDelta;
    _notifyActiveOnly();
  }

  void endStrokeDrag() {
    final strokeId = _draggingStrokeId;
    final totalDelta = _draggingStrokeOffset;
    if (strokeId == null) return;
    _draggingStrokeId = null;
    _draggingStrokeOffset = Offset.zero;
    final stroke = findStrokeById(strokeId);
    if (stroke != null) {
      if (totalDelta != Offset.zero) {
        stroke.translate(totalDelta);
        _pushUndo(_UndoAction(
          _UndoActionType.modifyStrokeMove,
          _StrokeMoveChange(stroke, totalDelta),
        ));
        _syncDirtyState();
      }
      _markSavedPageDirty(stroke.pageNumber);
    }
    _notifyBothLayers();
  }

  void cancelStrokeDrag() {
    final strokeId = _draggingStrokeId;
    if (strokeId == null) return;
    _draggingStrokeId = null;
    _draggingStrokeOffset = Offset.zero;
    final stroke = findStrokeById(strokeId);
    if (stroke != null) {
      _markSavedPageDirty(stroke.pageNumber);
    }
    _notifyBothLayers();
  }

  void deleteStroke(String id) {
    final idx = _strokes.indexWhere((s) => s.id == id);
    if (idx != -1) {
      final removed = _strokes.removeAt(idx);
      if (_draggingStrokeId == id) {
        _draggingStrokeId = null;
        _draggingStrokeOffset = Offset.zero;
      }
      _markSavedPageDirty(removed.pageNumber);
      _pushUndo(_UndoAction(_UndoActionType.removeStroke, _RemovedEntry(idx, removed)));
      _syncDirtyState();
      _notifySavedOnly();
    }
  }

  static double _distToSegmentSq(Offset p, Offset v, Offset w) {
    final l2 = (v - w).distanceSquared;
    if (l2 == 0.0) return (p - v).distanceSquared;
    final t = math.max(
      0.0,
      math.min(1.0, ((p.dx - v.dx) * (w.dx - v.dx) + (p.dy - v.dy) * (w.dy - v.dy)) / l2),
    );
    final projection = Offset(v.dx + t * (w.dx - v.dx), v.dy + t * (w.dy - v.dy));
    return (p - projection).distanceSquared;
  }

  // --- SHAPE DRAWING ---

  void startShape(Offset point) {
    _activeStrokePoints = null;
    _activeShapeStart = point;
    _activeShapeEnd = point;
    _notifyActiveOnly();
  }

  void updateShape(Offset point) {
    if (_activeShapeStart == null) return;
    _activeShapeEnd = point;
    _notifyActiveOnly();
  }

  void cancelActiveShape() {
    if (_activeShapeStart != null || _activeShapeEnd != null) {
      _activeShapeStart = null;
      _activeShapeEnd = null;
      _notifyActiveOnly();
    }
  }

  void endShape(ShapeType type, Color color, double strokeWidth, int pageNumber) {
    bool addedShape = false;
    if (_activeShapeStart != null && _activeShapeEnd != null) {
      final distanceSq = (_activeShapeEnd! - _activeShapeStart!).distanceSquared;
      if (distanceSq > 25.0) {
        final shape = DrawnShape(
          type: type,
          start: _activeShapeStart!,
          end: _activeShapeEnd!,
          color: color,
          strokeWidth: strokeWidth,
          pageNumber: pageNumber,
        );
        _shapes.add(shape);
        _pushUndo(_UndoAction(_UndoActionType.addShape, shape));
        _syncDirtyState();
        addedShape = true;
      }
    }
    final hadActive = _activeShapeStart != null || _activeShapeEnd != null;
    _activeShapeStart = null;
    _activeShapeEnd = null;
    if (addedShape) {
      _activeLayerNotifier.notify();
      notifyListeners();
    } else if (hadActive) {
      _notifyActiveOnly();
    }
  }

  void updateDrawnShape(DrawnShape updated) {
    final idx = _shapes.indexWhere((s) => s.id == updated.id);
    if (idx != -1) {
      _shapes[idx] = updated;
      _syncDirtyState();
      notifyListeners();
    }
  }

  void deleteDrawnShape(String id) {
    final idx = _shapes.indexWhere((s) => s.id == id);
    if (idx != -1) {
      final removed = _shapes.removeAt(idx);
      _pushUndo(_UndoAction(_UndoActionType.removeShape, _RemovedEntry(idx, removed)));
      _syncDirtyState();
      notifyListeners();
    }
  }

  void recordShapeModification(DrawnShape shape, Offset oldStart, Offset oldEnd) {
    if (shape.start != oldStart || shape.end != oldEnd) {
      _pushUndo(_UndoAction(
        _UndoActionType.modifyShape,
        _ShapeChange(shape, oldStart, oldEnd, shape.start, shape.end),
      ));
      _syncDirtyState();
      notifyListeners();
    }
  }

  // --- TEXT BOXES ---

  void addTextBox(DrawnTextBox tb) {
    _textBoxes.add(tb);
    _pushUndo(_UndoAction(_UndoActionType.addTextBox, tb));
    _syncDirtyState();
    notifyListeners();
  }

  void updateTextBox(DrawnTextBox updated) {
    final idx = _textBoxes.indexWhere((t) => t.id == updated.id);
    if (idx != -1) {
      _textBoxes[idx] = updated;
      _syncDirtyState();
      notifyListeners();
    }
  }

  void recordTextBoxLayoutModification(
    DrawnTextBox tb,
    Offset oldPosition,
    double? oldWidth,
  ) {
    if (tb.position != oldPosition || tb.width != oldWidth) {
      _pushUndo(_UndoAction(
        _UndoActionType.modifyTextBoxLayout,
        _TextBoxLayoutChange(tb, oldPosition, oldWidth, tb.position, tb.width),
      ));
      _syncDirtyState();
      notifyListeners();
    }
  }

  void deleteTextBox(String id) {
    final idx = _textBoxes.indexWhere((t) => t.id == id);
    if (idx != -1) {
      final removed = _textBoxes.removeAt(idx);
      // If an empty freshly created text box is cancelled without typing, drop its add action
      if (removed.text.trim().isEmpty &&
          _undoHistory.isNotEmpty &&
          _undoHistory.last.type == _UndoActionType.addTextBox &&
          identical(_undoHistory.last.data, removed)) {
        _undoHistory.removeLast();
      } else {
        _pushUndo(_UndoAction(_UndoActionType.removeTextBox, _RemovedEntry(idx, removed)));
      }
      _syncDirtyState();
      notifyListeners();
    }
  }

  // --- IMAGES ---

  void addImage(DrawnImage img) {
    _images.add(img);
    _pushUndo(_UndoAction(_UndoActionType.addImage, img));
    _syncDirtyState();
    notifyListeners();
  }

  void updateImage(DrawnImage updated) {
    final idx = _images.indexWhere((i) => i.id == updated.id);
    if (idx != -1) {
      _images[idx] = updated;
      _syncDirtyState();
      notifyListeners();
    }
  }

  void recordImageModification(
    DrawnImage img,
    Offset oldPosition,
    double oldWidth,
    double oldHeight,
  ) {
    if (img.position != oldPosition || img.width != oldWidth || img.height != oldHeight) {
      _pushUndo(_UndoAction(
        _UndoActionType.modifyImage,
        _ImageChange(img, oldPosition, oldWidth, oldHeight, img.position, img.width, img.height),
      ));
      _syncDirtyState();
      notifyListeners();
    }
  }

  void deleteImage(String id) {
    final idx = _images.indexWhere((i) => i.id == id);
    if (idx != -1) {
      final removed = _images.removeAt(idx);
      _pushUndo(_UndoAction(_UndoActionType.removeImage, _RemovedEntry(idx, removed)));
      _syncDirtyState();
      notifyListeners();
    }
  }

  // --- TEXT ANNOTATIONS (HIGHLIGHT, UNDERLINE, STRIKETHROUGH) ---

  void addTextAnnotation(DrawnTextAnnotation ta) {
    _textAnnotations.add(ta);
    _markSavedPageDirty(ta.pageNumber);
    _pushUndo(_UndoAction(_UndoActionType.addTextAnnotation, ta));
    _syncDirtyState();
    _notifySavedOnly();
  }

  void updateTextAnnotation(DrawnTextAnnotation updated) {
    final idx = _textAnnotations.indexWhere((a) => a.id == updated.id);
    if (idx != -1) {
      final prevPage = _textAnnotations[idx].pageNumber;
      _textAnnotations[idx] = updated;
      if (prevPage != updated.pageNumber) {
        _markSavedPageDirty(prevPage);
      }
      _markSavedPageDirty(updated.pageNumber);
      _syncDirtyState();
      _notifySavedOnly();
    }
  }

  void deleteTextAnnotation(String id) {
    final idx = _textAnnotations.indexWhere((a) => a.id == id);
    if (idx != -1) {
      final removed = _textAnnotations.removeAt(idx);
      _markSavedPageDirty(removed.pageNumber);
      _pushUndo(
        _UndoAction(_UndoActionType.removeTextAnnotation, _RemovedEntry(idx, removed)),
      );
      _syncDirtyState();
      _notifySavedOnly();
    }
  }

  DrawnTextAnnotation? hitTestTextAnnotation(Offset point, double tolerance) {
    for (int i = _textAnnotations.length - 1; i >= 0; i--) {
      final ta = _textAnnotations[i];
      if (!ta.getBounds().inflate(tolerance).contains(point)) continue;
      for (final rect in ta.rects) {
        if (rect.inflate(tolerance).contains(point)) {
          return ta;
        }
      }
    }
    return null;
  }

  // --- UNDO / REDO ---

  void _applyHistoryAction(_UndoAction action, {required bool isRedo}) {
    void applyAddOrRemove<T>(
      List<T> list,
      T item, {
      int? insertIndex,
      required bool shouldAdd,
      int? savedPage,
    }) {
      if (shouldAdd) {
        if (insertIndex != null) {
          list.insert(insertIndex.clamp(0, list.length), item);
        } else {
          list.add(item);
        }
      } else {
        list.remove(item);
      }
      if (savedPage != null) {
        _markSavedPageDirty(savedPage);
        _savedLayerNotifier.notify();
      }
    }

    switch (action.type) {
      case _UndoActionType.addStroke:
        final stroke = action.data as DrawingStroke;
        applyAddOrRemove(
          _strokes,
          stroke,
          shouldAdd: isRedo,
          savedPage: stroke.pageNumber,
        );
        break;
      case _UndoActionType.addShape:
        applyAddOrRemove(_shapes, action.data as DrawnShape, shouldAdd: isRedo);
        break;
      case _UndoActionType.addTextBox:
        applyAddOrRemove(_textBoxes, action.data as DrawnTextBox, shouldAdd: isRedo);
        break;
      case _UndoActionType.addImage:
        applyAddOrRemove(_images, action.data as DrawnImage, shouldAdd: isRedo);
        break;
      case _UndoActionType.addTextAnnotation:
        final ta = action.data as DrawnTextAnnotation;
        applyAddOrRemove(
          _textAnnotations,
          ta,
          shouldAdd: isRedo,
          savedPage: ta.pageNumber,
        );
        break;
      case _UndoActionType.removeStroke:
        final entry = action.data as _RemovedEntry;
        final stroke = entry.item as DrawingStroke;
        applyAddOrRemove(
          _strokes,
          stroke,
          insertIndex: entry.index,
          shouldAdd: !isRedo,
          savedPage: stroke.pageNumber,
        );
        break;
      case _UndoActionType.removeShape:
        final entry = action.data as _RemovedEntry;
        applyAddOrRemove(
          _shapes,
          entry.item as DrawnShape,
          insertIndex: entry.index,
          shouldAdd: !isRedo,
        );
        break;
      case _UndoActionType.removeTextBox:
        final entry = action.data as _RemovedEntry;
        applyAddOrRemove(
          _textBoxes,
          entry.item as DrawnTextBox,
          insertIndex: entry.index,
          shouldAdd: !isRedo,
        );
        break;
      case _UndoActionType.removeImage:
        final entry = action.data as _RemovedEntry;
        applyAddOrRemove(
          _images,
          entry.item as DrawnImage,
          insertIndex: entry.index,
          shouldAdd: !isRedo,
        );
        if (isRedo) {
          _enforceDeletedImageMemoryCap(_undoHistory);
        }
        break;
      case _UndoActionType.removeTextAnnotation:
        final entry = action.data as _RemovedEntry;
        final ta = entry.item as DrawnTextAnnotation;
        applyAddOrRemove(
          _textAnnotations,
          ta,
          insertIndex: entry.index,
          shouldAdd: !isRedo,
          savedPage: ta.pageNumber,
        );
        break;
      case _UndoActionType.modifyShape:
        final change = action.data as _ShapeChange;
        change.shape.start = isRedo ? change.newStart : change.oldStart;
        change.shape.end = isRedo ? change.newEnd : change.oldEnd;
        break;
      case _UndoActionType.modifyImage:
        final change = action.data as _ImageChange;
        change.image.position = isRedo ? change.newPosition : change.oldPosition;
        change.image.width = isRedo ? change.newWidth : change.oldWidth;
        change.image.height = isRedo ? change.newHeight : change.oldHeight;
        break;
      case _UndoActionType.modifyTextBoxLayout:
        final change = action.data as _TextBoxLayoutChange;
        change.textBox.position = isRedo ? change.newPosition : change.oldPosition;
        change.textBox.width = isRedo ? change.newWidth : change.oldWidth;
        break;
      case _UndoActionType.modifyStrokeMove:
        final change = action.data as _StrokeMoveChange;
        change.stroke.translate(isRedo ? change.delta : -change.delta);
        _markSavedPageDirty(change.stroke.pageNumber);
        _savedLayerNotifier.notify();
        break;
    }
  }

  void undo() {
    cancelStrokeDrag();
    if (_undoHistory.isEmpty) return;
    final action = _undoHistory.removeLast();
    _redoHistory.add(action);
    if (_redoHistory.length > _maxUndoHistory) {
      _redoHistory.removeFirst();
    }
    _applyHistoryAction(action, isRedo: false);
    _syncDirtyState();
    notifyListeners();
  }

  void redo() {
    cancelStrokeDrag();
    if (_redoHistory.isEmpty) return;
    final action = _redoHistory.removeLast();
    _undoHistory.add(action);
    if (_undoHistory.length > _maxUndoHistory) {
      _undoHistory.removeFirst();
    }
    _applyHistoryAction(action, isRedo: true);
    _syncDirtyState();
    notifyListeners();
  }

  void clearAll() {
    _strokes.clear();
    _shapes.clear();
    _textBoxes.clear();
    _images.clear();
    _textAnnotations.clear();
    _undoHistory.clear();
    _redoHistory.clear();
    _savedLayerRevision++;
    _savedPageRevisions.clear();
    _activeStrokePoints = null;
    _resetActivePathBatches();
    _draggingStrokeId = null;
    _draggingStrokeOffset = Offset.zero;
    _activeShapeStart = null;
    _activeShapeEnd = null;
    _mutationVersion++;
    _captureBaseline();
    _isDirty = false;
    _notifyBothLayers();
  }

  /// Replaces current in-memory annotations with restored Advanced models cleanly.
  void restorePersistedAnnotations({
    required List<DrawingStroke> strokes,
    required List<DrawnShape> shapes,
    required List<DrawnTextBox> textBoxes,
    required List<DrawnImage> images,
    required List<DrawnTextAnnotation> textAnnotations,
  }) {
    _strokes
      ..clear()
      ..addAll(strokes);
    _shapes
      ..clear()
      ..addAll(shapes);
    _textBoxes
      ..clear()
      ..addAll(textBoxes);
    _images
      ..clear()
      ..addAll(images);
    _textAnnotations
      ..clear()
      ..addAll(textAnnotations);
    _undoHistory.clear();
    _redoHistory.clear();
    _markAllSavedPagesDirty();
    _activeStrokePoints = null;
    _resetActivePathBatches();
    _draggingStrokeId = null;
    _draggingStrokeOffset = Offset.zero;
    _activeShapeStart = null;
    _activeShapeEnd = null;
    _mutationVersion++;
    _captureBaseline();
    _isDirty = false;
    _notifyBothLayers();
  }
}
