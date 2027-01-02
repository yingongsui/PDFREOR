import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import '../../controllers/drawing_controller.dart';
import '../../models/editor_models.dart';

const double kShapeCanvasPadding = 48.0;
const double kStrokeDragHitExtraPadding = 8.0;
const double kStrokeDragMinHalfExtent = 16.0;

Rect paddedShapeBounds(DrawnShape shape, [double padding = kShapeCanvasPadding]) {
  final minX = math.min(shape.start.dx, shape.end.dx) - padding;
  final maxX = math.max(shape.start.dx, shape.end.dx) + padding;
  final minY = math.min(shape.start.dy, shape.end.dy) - padding;
  final maxY = math.max(shape.start.dy, shape.end.dy) + padding;
  return Rect.fromLTRB(minX, minY, maxX, maxY);
}

Rect paddedStrokeBounds(DrawingStroke stroke) {
  final padding = math.max(
    kStrokeDragMinHalfExtent,
    6.0 + stroke.strokeWidth * 0.5 + kStrokeDragHitExtraPadding,
  );
  return stroke.getBounds().inflate(padding);
}

Rect paddedImageBounds(DrawnImage image, [double padding = 64.0]) {
  return Rect.fromLTWH(
    image.position.dx,
    image.position.dy,
    image.width,
    image.height,
  ).inflate(padding);
}

bool isPointWithinSelectedBounds(
  DrawingController controller,
  Offset docPos, {
  String? selectedShapeId,
  String? selectedStrokeId,
  String? selectedImageId,
  double scale = 1.0,
}) {
  final clampedScale = scale.clamp(0.2, 5.0);
  final selectedShape = controller.findShapeById(selectedShapeId);
  if (selectedShape != null) {
    final shapePad = math.max(kShapeCanvasPadding, 28.0 / clampedScale);
    if (paddedShapeBounds(selectedShape, shapePad).contains(docPos)) {
      return true;
    }
  }
  final selectedStroke = controller.findStrokeById(selectedStrokeId);
  if (selectedStroke != null && paddedStrokeBounds(selectedStroke).contains(docPos)) {
    return true;
  }
  final selectedImage = controller.findImageById(selectedImageId);
  if (selectedImage != null) {
    final imagePad = math.max(64.0, 32.0 / clampedScale);
    if (paddedImageBounds(selectedImage, imagePad).contains(docPos)) {
      return true;
    }
  }
  return false;
}

class StylusDrawingGestureRecognizer extends OneSequenceGestureRecognizer {
  bool stylusOnly;
  bool isDrawingMode;
  EditorTool activeTool;
  ShapeType activeShape;
  Color activeColor;
  double activeStrokeWidth;
  int currentPage;
  int Function()? currentPageGetter;
  DrawingController controller;
  TransformationController? transformationController;
  bool isHardwareButtonPressed;
  ShapeType? oneShotShape;
  VoidCallback? onOneShotShapeCompleted;
  VoidCallback? onStylusDetected;
  VoidCallback? onStylusDrawStarted;
  VoidCallback? onShapeCompleted;
  String? selectedShapeId;
  String? selectedStrokeId;
  String? selectedImageId;

  static const double _touchCommitSlop = 6.0;

  int? _activePointerId;
  bool _pendingTouchDecision = false;
  Offset? _pendingTouchDownScreen;
  Offset? _pendingTouchDownDoc;
  double _pendingTouchPressure = 1.0;
  bool _pendingTouchIsEraser = false;
  bool _pendingTouchIsOneShot = false;

  StylusDrawingGestureRecognizer({
    required this.stylusOnly,
    required this.isDrawingMode,
    required this.activeTool,
    required this.activeShape,
    required this.activeColor,
    required this.activeStrokeWidth,
    required this.currentPage,
    this.currentPageGetter,
    required this.controller,
    this.transformationController,
    this.isHardwareButtonPressed = false,
    this.oneShotShape,
    this.onOneShotShapeCompleted,
    this.onStylusDetected,
    this.onStylusDrawStarted,
    this.onShapeCompleted,
    this.selectedShapeId,
    this.selectedStrokeId,
    this.selectedImageId,
  });

  void update({
    required bool stylusOnly,
    required bool isDrawingMode,
    required EditorTool activeTool,
    required ShapeType activeShape,
    required Color activeColor,
    required double activeStrokeWidth,
    required int currentPage,
    int Function()? currentPageGetter,
    required DrawingController controller,
    TransformationController? transformationController,
    bool isHardwareButtonPressed = false,
    ShapeType? oneShotShape,
    VoidCallback? onOneShotShapeCompleted,
    VoidCallback? onStylusDetected,
    VoidCallback? onStylusDrawStarted,
    VoidCallback? onShapeCompleted,
    String? selectedShapeId,
    String? selectedStrokeId,
    String? selectedImageId,
  }) {
    this.stylusOnly = stylusOnly;
    this.isDrawingMode = isDrawingMode;
    this.activeTool = activeTool;
    this.activeShape = activeShape;
    this.activeColor = activeColor;
    this.activeStrokeWidth = activeStrokeWidth;
    this.currentPage = currentPage;
    this.currentPageGetter = currentPageGetter;
    this.controller = controller;
    this.transformationController = transformationController;
    this.isHardwareButtonPressed = isHardwareButtonPressed;
    this.oneShotShape = oneShotShape;
    this.onOneShotShapeCompleted = onOneShotShapeCompleted;
    this.onStylusDetected = onStylusDetected;
    this.onStylusDrawStarted = onStylusDrawStarted;
    this.onShapeCompleted = onShapeCompleted;
    this.selectedShapeId = selectedShapeId;
    this.selectedStrokeId = selectedStrokeId;
    this.selectedImageId = selectedImageId;
  }

  bool _isEraserActive(PointerEvent event) {
    return activeTool == EditorTool.eraser ||
        isHardwareButtonPressed ||
        isEraserButtonPressed(event);
  }

  Offset _getDocPoint(Offset screenPoint) {
    if (transformationController != null) {
      return transformationController!.toScene(screenPoint);
    }
    return screenPoint;
  }

  void _beginGestureAction({
    required Offset docPos,
    required double pressure,
    required bool isEraser,
    required bool isOneShot,
  }) {
    if (isOneShot) {
      controller.startShape(docPos);
    } else if (isEraser) {
      controller.eraseAt(docPos);
    } else if (activeTool == EditorTool.shape) {
      controller.startShape(docPos);
    } else {
      if (activeTool != EditorTool.pen) {
        onStylusDrawStarted?.call();
      }
      controller.startStroke(docPos, pressure, strokeWidth: activeStrokeWidth);
    }
  }

  void _clearPendingTouch() {
    _pendingTouchDecision = false;
    _pendingTouchDownScreen = null;
    _pendingTouchDownDoc = null;
    _pendingTouchPressure = 1.0;
    _pendingTouchIsEraser = false;
    _pendingTouchIsOneShot = false;
  }

  @override
  void addAllowedPointer(PointerDownEvent event) {
    final isStylus = isStylusPointer(event);

    // If a second pointer lands while a touch decision is still pending,
    // yield the arena so two-finger pinch/zoom runs without dots or erases.
    if (_activePointerId != null) {
      if (_pendingTouchDecision && !isStylus) {
        final prevId = _activePointerId!;
        _clearPendingTouch();
        _activePointerId = null;
        stopTrackingPointer(prevId);
        resolve(GestureDisposition.rejected);
      }
      return;
    }

    if (isStylus) {
      onStylusDetected?.call();
    }

    final isOneShot = oneShotShape != null;
    final docPos = _getDocPoint(event.localPosition);

    if (isOneShot) {
      _activePointerId = event.pointer;
      startTrackingPointer(event.pointer, event.transform);
      if (isStylus) {
        resolve(GestureDisposition.accepted);
        _beginGestureAction(
          docPos: docPos,
          pressure: event.pressure,
          isEraser: false,
          isOneShot: true,
        );
      } else {
        _pendingTouchDecision = true;
        _pendingTouchDownScreen = event.localPosition;
        _pendingTouchDownDoc = docPos;
        _pendingTouchPressure = event.pressure;
        _pendingTouchIsEraser = false;
        _pendingTouchIsOneShot = true;
      }
      return;
    }

    if (!isStylus &&
        isPointWithinSelectedBounds(
          controller,
          docPos,
          selectedShapeId: selectedShapeId,
          selectedStrokeId: selectedStrokeId,
          selectedImageId: selectedImageId,
          scale: transformationController?.value.getMaxScaleOnAxis() ?? 1.0,
        )) {
      return;
    }

    if (!isStylus && activeTool == EditorTool.select) {
      return;
    }

    if (stylusOnly) {
      if (!isStylus) {
        return;
      }
    } else {
      if (!isDrawingMode && !isStylus) {
        return;
      }
    }

    final isEraser = _isEraserActive(event);
    _activePointerId = event.pointer;
    startTrackingPointer(event.pointer, event.transform);

    if (isStylus) {
      resolve(GestureDisposition.accepted);
      _beginGestureAction(
        docPos: docPos,
        pressure: event.pressure,
        isEraser: isEraser,
        isOneShot: false,
      );
    } else {
      _pendingTouchDecision = true;
      _pendingTouchDownScreen = event.localPosition;
      _pendingTouchDownDoc = docPos;
      _pendingTouchPressure = event.pressure;
      _pendingTouchIsEraser = isEraser;
      _pendingTouchIsOneShot = false;
    }
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _activePointerId) {
      return;
    }

    final docPos = _getDocPoint(event.localPosition);
    final isEraser = _isEraserActive(event);
    final isOneShot = oneShotShape != null;

    if (event is PointerMoveEvent) {
      if (_pendingTouchDecision) {
        final downScreen = _pendingTouchDownScreen;
        final downDoc = _pendingTouchDownDoc;
        if (downScreen == null || downDoc == null) return;
        if ((event.localPosition - downScreen).distance < _touchCommitSlop) {
          return;
        }
        final pendingEraser = _pendingTouchIsEraser;
        final pendingOneShot = _pendingTouchIsOneShot;
        final pendingPressure = _pendingTouchPressure;
        _clearPendingTouch();
        resolve(GestureDisposition.accepted);
        _beginGestureAction(
          docPos: downDoc,
          pressure: pendingPressure,
          isEraser: pendingEraser,
          isOneShot: pendingOneShot,
        );
      }

      if (isEraser && !isOneShot) {
        if (controller.activeStrokePoints != null) {
          controller.cancelActiveStroke();
        }
        controller.eraseAt(docPos);
      } else if (isOneShot || activeTool == EditorTool.shape) {
        controller.updateShape(docPos);
      } else {
        controller.addStrokePoint(docPos, event.pressure, strokeWidth: activeStrokeWidth);
      }
    } else if (event is PointerCancelEvent) {
      if (_pendingTouchDecision) {
        _clearPendingTouch();
      } else {
        controller.cancelActiveStroke();
        controller.cancelActiveShape();
      }
      _activePointerId = null;
      stopTrackingPointer(event.pointer);
    } else if (event is PointerUpEvent) {
      if (_pendingTouchDecision) {
        final downDoc = _pendingTouchDownDoc ?? docPos;
        final pendingEraser = _pendingTouchIsEraser;
        final pendingOneShot = _pendingTouchIsOneShot;
        final pendingPressure = _pendingTouchPressure;
        _clearPendingTouch();
        resolve(GestureDisposition.accepted);
        _beginGestureAction(
          docPos: downDoc,
          pressure: pendingPressure,
          isEraser: pendingEraser,
          isOneShot: pendingOneShot,
        );
      }

      final page = currentPageGetter?.call() ?? currentPage;
      if (isEraser && !isOneShot) {
        controller.cancelActiveStroke();
      } else if (isOneShot) {
        controller.endShape(oneShotShape!, activeColor, activeStrokeWidth, page);
        onOneShotShapeCompleted?.call();
      } else if (activeTool == EditorTool.shape) {
        final distance = (controller.activeShapeEnd != null && controller.activeShapeStart != null)
            ? (controller.activeShapeEnd! - controller.activeShapeStart!).distance
            : 0.0;
        if (distance <= 5) {
          controller.startShape(docPos - const Offset(50, 30));
          controller.updateShape(docPos + const Offset(50, 30));
        }
        controller.endShape(activeShape, activeColor, activeStrokeWidth, page);
        onShapeCompleted?.call();
      } else {
        controller.endStroke(activeColor, activeStrokeWidth, page);
      }
      _activePointerId = null;
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  String get debugDescription => 'stylusDrawing';

  @override
  void didStopTrackingLastPointer(int pointer) {
    _activePointerId = null;
  }
}
