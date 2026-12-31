import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import '../../controllers/drawing_controller.dart';
import '../../models/editor_models.dart';

class PagePictureEntry {
  final Rect bounds;
  final ui.Picture picture;

  const PagePictureEntry(this.bounds, this.picture);
}

class SavedLayerPictureCache {
  final Map<int, PagePictureEntry> _entries = {};
  final Map<int, int> _builtPageRevisions = {};
  DrawingController? _builtForController;
  int _builtLayerRevision = -1;
  String? _builtExcludedStrokeId;
  int _totalPageBuilds = 0;

  @visibleForTesting
  int get debugCachedPageCount => _entries.length;

  @visibleForTesting
  int get debugTotalPageBuilds => _totalPageBuilds;

  void invalidate([int? pageNumber]) {
    if (pageNumber != null) {
      _entries.remove(pageNumber)?.picture.dispose();
      _builtPageRevisions.remove(pageNumber);
      _builtLayerRevision = -1;
      return;
    }
    _disposePictures();
  }

  void _disposePictures() {
    if (_entries.isNotEmpty) {
      for (final entry in _entries.values) {
        entry.picture.dispose();
      }
      _entries.clear();
    }
    _builtPageRevisions.clear();
    _builtLayerRevision = -1;
    _builtExcludedStrokeId = null;
  }

  Map<int, PagePictureEntry> getOrBuild(DrawingController controller) {
    final excludedStrokeId = controller.draggingStrokeId;
    if (!identical(_builtForController, controller)) {
      _disposePictures();
      _builtForController = controller;
    } else if (_builtLayerRevision == controller.savedLayerRevision &&
        _builtExcludedStrokeId == excludedStrokeId) {
      return _entries;
    }

    if (controller.strokes.isEmpty && controller.textAnnotations.isEmpty) {
      _disposePictures();
      _builtForController = controller;
      _builtLayerRevision = controller.savedLayerRevision;
      _builtExcludedStrokeId = excludedStrokeId;
      return _entries;
    }

    final targetRevisions = controller.savedPageRevisions;
    final dirtyPages = <int>{};
    for (final entry in targetRevisions.entries) {
      if (_builtPageRevisions[entry.key] != entry.value) {
        dirtyPages.add(entry.key);
      }
    }
    for (final cachedPage in _entries.keys) {
      if (!targetRevisions.containsKey(cachedPage)) {
        dirtyPages.add(cachedPage);
      }
    }

    if (dirtyPages.isEmpty) {
      _builtLayerRevision = controller.savedLayerRevision;
      _builtExcludedStrokeId = excludedStrokeId;
      return _entries;
    }

    for (final page in dirtyPages) {
      _entries.remove(page)?.picture.dispose();
      final rev = targetRevisions[page];
      if (rev != null) {
        _builtPageRevisions[page] = rev;
      } else {
        _builtPageRevisions.remove(page);
      }
    }

    final annotationsByPage = <int, List<DrawnTextAnnotation>>{};
    final strokesByPage = <int, List<DrawingStroke>>{};
    final pageBounds = <int, Rect>{};

    void expandPageBounds(int page, Rect r) {
      final prev = pageBounds[page];
      pageBounds[page] = prev == null ? r : prev.expandToInclude(r);
    }

    for (final ta in controller.textAnnotations) {
      if (!dirtyPages.contains(ta.pageNumber)) continue;
      annotationsByPage.putIfAbsent(ta.pageNumber, () => []).add(ta);
      expandPageBounds(ta.pageNumber, ta.getBounds().inflate(4.0));
    }

    for (final st in controller.strokes) {
      if (st.id == excludedStrokeId || !dirtyPages.contains(st.pageNumber)) {
        continue;
      }
      strokesByPage.putIfAbsent(st.pageNumber, () => []).add(st);
      expandPageBounds(st.pageNumber, st.getBounds().inflate(st.strokeWidth + 8.0));
    }

    if (pageBounds.isEmpty) {
      _builtLayerRevision = controller.savedLayerRevision;
      _builtExcludedStrokeId = excludedStrokeId;
      return _entries;
    }

    final highlightPaint = Paint()
      ..style = PaintingStyle.fill
      ..blendMode = BlendMode.multiply;
    final underlinePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    final strikePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    final strokePaint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final dotPaint = Paint()..style = PaintingStyle.fill;

    for (final pageNumber in pageBounds.keys) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      final pageAnnotations = annotationsByPage[pageNumber];
      if (pageAnnotations != null) {
        for (final ta in pageAnnotations) {
          switch (ta.type) {
            case TextAnnotationType.highlight:
              highlightPaint.color = ta.color.withValues(alpha: 0.38);
              for (final rect in ta.rects) {
                canvas.drawRect(rect, highlightPaint);
              }
              break;
            case TextAnnotationType.underline:
              underlinePaint.color = ta.color;
              for (final rect in ta.rects) {
                canvas.drawLine(rect.bottomLeft, rect.bottomRight, underlinePaint);
              }
              break;
            case TextAnnotationType.strikethrough:
              strikePaint.color = ta.color;
              for (final rect in ta.rects) {
                final midY = (rect.top + rect.bottom) * 0.5;
                canvas.drawLine(Offset(rect.left, midY), Offset(rect.right, midY), strikePaint);
              }
              break;
          }
        }
      }

      final pageStrokes = strokesByPage[pageNumber];
      if (pageStrokes != null) {
        for (final st in pageStrokes) {
          if (st.points.isEmpty) continue;
          if (st.points.length == 1) {
            dotPaint.color = st.color;
            final p = st.points.first;
            final r = math.max(0.5, (st.strokeWidth * p.pressure) * 0.5);
            canvas.drawCircle(p.offset, r, dotPaint);
            continue;
          }
          strokePaint.color = st.color;
          final batches = st.getPathBatches();
          for (final batch in batches) {
            strokePaint.strokeWidth = batch.strokeWidth;
            canvas.drawPath(batch.path, strokePaint);
          }
        }
      }

      _entries[pageNumber] = PagePictureEntry(
        pageBounds[pageNumber]!,
        recorder.endRecording(),
      );
      _totalPageBuilds++;
    }

    _builtLayerRevision = controller.savedLayerRevision;
    _builtExcludedStrokeId = excludedStrokeId;
    return _entries;
  }

  void dispose() {
    _disposePictures();
    _builtForController = null;
  }
}

final Paint _selectionTaPaint = Paint()..style = PaintingStyle.stroke;
final Paint _selectionGlowPaint = Paint()
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..style = PaintingStyle.stroke;
final Paint _selectionBoxPaint = Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = 1.2;
final Paint _shapePreviewPaint = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
final Paint _activeDotPaint = Paint()..style = PaintingStyle.fill;
final Paint _activeStrokePaint = Paint()
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..style = PaintingStyle.stroke;

void paintStrokePoints(Canvas canvas, List<StrokePoint> points, Color color, double baseWidth) {
  if (points.isEmpty) return;
  if (points.length == 1) {
    _activeDotPaint.color = color;
    final r = math.max(0.5, (baseWidth * points.first.pressure) * 0.5);
    canvas.drawCircle(points.first.offset, r, _activeDotPaint);
    return;
  }

  _activeStrokePaint.color = color;
  final batches = DrawingStroke.buildStrokePathBatches(points, baseWidth);
  for (final batch in batches) {
    _activeStrokePaint.strokeWidth = batch.strokeWidth;
    canvas.drawPath(batch.path, _activeStrokePaint);
  }
}

class SavedAnnotationsPainter extends CustomPainter {
  final DrawingController controller;
  final SavedLayerPictureCache pictureCache;
  final TransformationController? transformationController;
  final String? selectedStrokeId;
  final String? selectedTextAnnotationId;
  final Color selectionColor;

  SavedAnnotationsPainter({
    required super.repaint,
    required this.controller,
    required this.pictureCache,
    this.transformationController,
    this.selectedStrokeId,
    this.selectedTextAnnotationId,
    this.selectionColor = const Color(0xFF1E90FF),
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (controller.strokes.isEmpty && controller.textAnnotations.isEmpty) {
      return;
    }

    final tc = transformationController;
    final Rect visibleDocRect;
    if (tc != null) {
      final p1 = tc.toScene(Offset.zero);
      final p2 = tc.toScene(Offset(size.width, size.height));
      visibleDocRect = Rect.fromPoints(p1, p2).inflate(48.0);
      canvas.save();
      canvas.transform(tc.value.storage);
    } else {
      visibleDocRect = (Offset.zero & size).inflate(48.0);
    }

    // 1. Replay per-page pre-recorded Pictures for O(visible pages) rendering during pan/zoom
    final entries = pictureCache.getOrBuild(controller);
    for (final entry in entries.values) {
      if (entry.bounds.overlaps(visibleDocRect)) {
        canvas.drawPicture(entry.picture);
      }
    }

    // 2. Render selection highlights on top without invalidating Picture cache
    final selectedTa = controller.findTextAnnotationById(selectedTextAnnotationId);
    if (selectedTa != null) {
      _selectionTaPaint
        ..color = selectionColor
        ..strokeWidth =
            selectedTa.type == TextAnnotationType.highlight ? 1.5 : 1.0;
      final pad = selectedTa.type == TextAnnotationType.highlight ? 1.5 : 2.0;
      for (final rect in selectedTa.rects) {
        canvas.drawRect(rect.inflate(pad), _selectionTaPaint);
      }
    }

    final selectedStroke = controller.findStrokeById(selectedStrokeId);
    if (selectedStroke != null &&
        selectedStroke.id != controller.draggingStrokeId) {
      _selectionGlowPaint.color = selectionColor.withValues(alpha: 0.38);
      for (final batch in selectedStroke.getPathBatches()) {
        _selectionGlowPaint.strokeWidth = batch.strokeWidth + 10.0;
        canvas.drawPath(batch.path, _selectionGlowPaint);
      }
      final bounds = selectedStroke.getBounds().inflate(6.0 + selectedStroke.strokeWidth * 0.5);
      _selectionBoxPaint.color = selectionColor.withValues(alpha: 0.75);
      canvas.drawRRect(
        RRect.fromRectAndRadius(bounds, const Radius.circular(8)),
        _selectionBoxPaint,
      );
    }

    if (tc != null) {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant SavedAnnotationsPainter oldDelegate) {
    return oldDelegate.selectedStrokeId != selectedStrokeId ||
        oldDelegate.selectedTextAnnotationId != selectedTextAnnotationId ||
        oldDelegate.transformationController != transformationController ||
        oldDelegate.pictureCache != pictureCache ||
        oldDelegate.controller != controller ||
        oldDelegate.selectionColor != selectionColor;
  }
}

class ActiveAnnotationPainter extends CustomPainter {
  final DrawingController controller;
  final TransformationController? transformationController;
  final Color currentColor;
  final double currentStrokeWidth;
  final ShapeType shapeType;
  final Color selectionColor;

  ActiveAnnotationPainter({
    required super.repaint,
    required this.controller,
    this.transformationController,
    required this.currentColor,
    required this.currentStrokeWidth,
    required this.shapeType,
    this.selectionColor = const Color(0xFF1E90FF),
  });

  @override
  void paint(Canvas canvas, Size size) {
    final activePoints = controller.activeStrokePoints;
    final hasStroke = activePoints != null && activePoints.isNotEmpty;
    final hasShape = controller.activeShapeStart != null &&
        controller.activeShapeEnd != null;
    final draggingStroke = controller.findStrokeById(controller.draggingStrokeId);
    if (!hasStroke && !hasShape && draggingStroke == null) {
      return;
    }

    final tc = transformationController;
    if (tc != null) {
      canvas.save();
      canvas.transform(tc.value.storage);
    }

    if (draggingStroke != null && draggingStroke.points.isNotEmpty) {
      final dragOffset = controller.draggingStrokeOffset;
      canvas.save();
      canvas.translate(dragOffset.dx, dragOffset.dy);
      if (draggingStroke.points.length == 1) {
        final p = draggingStroke.points.first;
        final r = math.max(0.5, (draggingStroke.strokeWidth * p.pressure) * 0.5);
        _activeDotPaint.color = draggingStroke.color;
        canvas.drawCircle(p.offset, r, _activeDotPaint);
      } else {
        final batches = draggingStroke.getPathBatches();
        _selectionGlowPaint.color = selectionColor.withValues(alpha: 0.38);
        for (final batch in batches) {
          _selectionGlowPaint.strokeWidth = batch.strokeWidth + 10.0;
          canvas.drawPath(batch.path, _selectionGlowPaint);
        }
        _activeStrokePaint.color = draggingStroke.color;
        for (final batch in batches) {
          _activeStrokePaint.strokeWidth = batch.strokeWidth;
          canvas.drawPath(batch.path, _activeStrokePaint);
        }
      }
      final bounds = draggingStroke
          .getBounds()
          .inflate(6.0 + draggingStroke.strokeWidth * 0.5);
      _selectionBoxPaint.color = selectionColor.withValues(alpha: 0.75);
      canvas.drawRRect(
        RRect.fromRectAndRadius(bounds, const Radius.circular(8)),
        _selectionBoxPaint,
      );
      canvas.restore();
    }

    if (hasStroke) {
      final batches = controller.activeStrokeBatches;
      if (batches.isNotEmpty && controller.activePathBaseWidth == currentStrokeWidth) {
        _activeStrokePaint.color = currentColor;
        for (final batch in batches) {
          _activeStrokePaint.strokeWidth = batch.strokeWidth;
          canvas.drawPath(batch.path, _activeStrokePaint);
        }
      } else {
        paintStrokePoints(
          canvas,
          activePoints,
          currentColor,
          currentStrokeWidth,
        );
      }
    }

    if (hasShape) {
      _drawShapePreview(
        canvas,
        shapeType,
        controller.activeShapeStart!,
        controller.activeShapeEnd!,
        currentColor,
        currentStrokeWidth,
      );
    }

    if (tc != null) {
      canvas.restore();
    }
  }

  void _drawShapePreview(
    Canvas canvas,
    ShapeType type,
    Offset start,
    Offset end,
    Color color,
    double strokeWidth,
  ) {
    _shapePreviewPaint
      ..color = color
      ..strokeWidth = strokeWidth;

    paintShapeOnCanvas(canvas, type, start, end, _shapePreviewPaint);
  }

  @override
  bool shouldRepaint(covariant ActiveAnnotationPainter oldDelegate) {
    return oldDelegate.currentColor != currentColor ||
        oldDelegate.currentStrokeWidth != currentStrokeWidth ||
        oldDelegate.shapeType != shapeType ||
        oldDelegate.transformationController != transformationController ||
        oldDelegate.controller != controller ||
        oldDelegate.selectionColor != selectionColor;
  }
}
