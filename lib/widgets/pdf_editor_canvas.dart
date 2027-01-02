import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import '../controllers/drawing_controller.dart';
import '../models/editor_models.dart';
import '../services/editor_settings_service.dart';
import 'canvas/editor_canvas_painters.dart';
import 'canvas/stylus_drawing_gesture_recognizer.dart';
import 'pdf_canvas_items.dart';

export 'pdf_canvas_items.dart' show kEditableElementRegionGroup;

class PdfEditorCanvas extends StatefulWidget {
  final DrawingController controller;
  final TransformationController? transformationController;
  final EditorTool activeTool;
  final ShapeType activeShape;
  final Color activeColor;
  final double activeStrokeWidth;
  final int currentPage;
  final int Function()? currentPageGetter;
  final ShapeType? oneShotShape;
  final VoidCallback? onOneShotShapeCompleted;
  final VoidCallback? onCancelOneShotShape;
  final bool hasActiveTextSelection;
  final String? editingTextBoxId;
  final ValueChanged<String?>? onEditingTextBoxChanged;
  final String? selectedShapeId;
  final ValueChanged<String?>? onSelectedShapeChanged;
  final String? selectedStrokeId;
  final ValueChanged<String?>? onSelectedStrokeChanged;
  final String? selectedImageId;
  final ValueChanged<String?>? onSelectedImageChanged;
  final String? selectedTextAnnotationId;
  final ValueChanged<String?>? onSelectedTextAnnotationChanged;
  final ValueChanged<bool>? onPointerEraserStateChanged;
  final ValueChanged<Offset> onAddTextBoxRequested;
  final ValueChanged<Offset>? onAddLatexBoxRequested;
  final VoidCallback? onShapeCompleted;
  final VoidCallback? onStylusDrawStarted;
  final AppFontFamily textBoxFont;

  const PdfEditorCanvas({
    super.key,
    required this.controller,
    this.transformationController,
    required this.activeTool,
    required this.activeShape,
    required this.activeColor,
    required this.activeStrokeWidth,
    required this.currentPage,
    this.currentPageGetter,
    this.oneShotShape,
    this.onOneShotShapeCompleted,
    this.onCancelOneShotShape,
    this.hasActiveTextSelection = false,
    this.editingTextBoxId,
    this.onEditingTextBoxChanged,
    this.selectedShapeId,
    this.onSelectedShapeChanged,
    this.selectedStrokeId,
    this.onSelectedStrokeChanged,
    this.selectedImageId,
    this.onSelectedImageChanged,
    this.selectedTextAnnotationId,
    this.onSelectedTextAnnotationChanged,
    this.onPointerEraserStateChanged,
    required this.onAddTextBoxRequested,
    this.onAddLatexBoxRequested,
    this.onShapeCompleted,
    this.onStylusDrawStarted,
    this.textBoxFont = AppFontFamily.sansSerif,
  });

  @override
  State<PdfEditorCanvas> createState() => _PdfEditorCanvasState();
}

class _PdfEditorCanvasState extends State<PdfEditorCanvas> {
  static const double _cullWindowBuffer = 1200.0;
  static const double _cullSafetyMargin = 320.0;

  late Listenable _savedPaintListenable;
  late Listenable _activePaintListenable;
  final SavedLayerPictureCache _pictureCache = SavedLayerPictureCache();
  final ValueNotifier<Rect?> _cullWindowNotifier = ValueNotifier<Rect?>(null);
  Size _viewportSize = Size.zero;

  @override
  void initState() {
    super.initState();
    widget.transformationController?.addListener(_onTransformationChanged);
    _rebuildPaintListenables();
  }

  void _onTransformationChanged() {
    _updateCullWindow();
  }

  Rect? _computeVisibleDocRect(Size size) {
    final tc = widget.transformationController;
    if (tc == null || size.isEmpty || !size.isFinite) return null;
    final p1 = tc.toScene(Offset.zero);
    final p2 = tc.toScene(Offset(size.width, size.height));
    final rect = Rect.fromPoints(p1, p2);
    return rect.isFinite ? rect : null;
  }

  void _updateCullWindow({bool force = false}) {
    final visibleRect = _computeVisibleDocRect(_viewportSize);
    if (visibleRect == null) {
      if (_cullWindowNotifier.value != null) {
        _cullWindowNotifier.value = null;
      }
      return;
    }

    final current = _cullWindowNotifier.value;
    if (!force && current != null) {
      final guard = visibleRect.inflate(_cullSafetyMargin);
      final maxSpan = (visibleRect.width + _cullWindowBuffer * 2) * 2.5;
      if (current.contains(guard.topLeft) &&
          current.contains(guard.bottomRight) &&
          current.width <= maxSpan) {
        return;
      }
    }
    _cullWindowNotifier.value = visibleRect.inflate(_cullWindowBuffer);
  }

  Rect? _effectiveCullWindow(Rect? cachedWindow, Size size) {
    final visibleRect = _computeVisibleDocRect(size);
    if (visibleRect == null) return null;
    if (cachedWindow == null) {
      return visibleRect.inflate(_cullWindowBuffer);
    }
    if (cachedWindow.contains(visibleRect.topLeft) &&
        cachedWindow.contains(visibleRect.bottomRight)) {
      return cachedWindow;
    }
    return cachedWindow.expandToInclude(visibleRect.inflate(_cullWindowBuffer));
  }

  bool _isShapeVisible(DrawnShape shape, Rect? cullWindow) {
    if (cullWindow == null || _selectedShapeId == shape.id) return true;
    return paddedShapeBounds(shape).overlaps(cullWindow);
  }

  bool _isImageVisible(DrawnImage img, Rect? cullWindow) {
    if (cullWindow == null || _selectedImageId == img.id) return true;
    final rect = Rect.fromLTWH(
      img.position.dx,
      img.position.dy,
      img.width,
      img.height,
    ).inflate(48.0);
    return rect.overlaps(cullWindow);
  }

  bool _isTextBoxVisible(DrawnTextBox tb, Rect? cullWindow) {
    if (cullWindow == null || widget.editingTextBoxId == tb.id) return true;
    int lineCount = 1;
    for (int i = 0; i < tb.text.length; i++) {
      if (tb.text.codeUnitAt(i) == 10) lineCount++;
    }
    final approxLines = lineCount + (tb.text.length ~/ 16);
    final estWidth = math.max(tb.width ?? 640.0, 640.0);
    final estHeight = math.max(360.0, (approxLines + 4) * tb.fontSize * 2.2);
    final rect = Rect.fromLTWH(
      tb.position.dx,
      tb.position.dy,
      estWidth,
      estHeight,
    ).inflate(120.0);
    return rect.overlaps(cullWindow);
  }

  void _rebuildPaintListenables() {
    final tc = widget.transformationController;
    _savedPaintListenable = tc != null
        ? Listenable.merge([widget.controller.savedLayerListenable, tc])
        : widget.controller.savedLayerListenable;
    _activePaintListenable = tc != null
        ? Listenable.merge([widget.controller.activeLayerListenable, tc])
        : widget.controller.activeLayerListenable;
  }

  String? get _selectedShapeId => widget.selectedShapeId;
  String? get _selectedStrokeId => widget.selectedStrokeId;
  String? get _selectedImageId => widget.selectedImageId;
  String? get _selectedTextAnnotationId => widget.selectedTextAnnotationId;

  void _setSelectedShape(String? id) {
    widget.onSelectedShapeChanged?.call(id);
  }

  void _setSelectedStroke(String? id) {
    widget.onSelectedStrokeChanged?.call(id);
  }

  void _setSelectedImage(String? id) {
    widget.onSelectedImageChanged?.call(id);
  }

  void _setSelectedTextAnnotation(String? id) {
    widget.onSelectedTextAnnotationChanged?.call(id);
  }

  void _clearAllSelections({
    String? exceptShapeId,
    String? exceptStrokeId,
    String? exceptImageId,
    String? exceptTextId,
  }) {
    if (exceptShapeId != null) {
      _setSelectedShape(exceptShapeId);
    } else if (_selectedShapeId != null) {
      _setSelectedShape(null);
    }
    if (exceptStrokeId != null) {
      _setSelectedStroke(exceptStrokeId);
    } else if (_selectedStrokeId != null) {
      _setSelectedStroke(null);
    }
    if (exceptImageId != null) {
      _setSelectedImage(exceptImageId);
    } else if (_selectedImageId != null) {
      _setSelectedImage(null);
    }
    if (exceptTextId != null) {
      _setSelectedTextAnnotation(exceptTextId);
    } else if (_selectedTextAnnotationId != null) {
      _setSelectedTextAnnotation(null);
    }
  }

  bool get _isDrawingMode =>
      widget.activeTool == EditorTool.pen ||
      widget.activeTool == EditorTool.shape ||
      widget.activeTool == EditorTool.eraser ||
      widget.activeTool == EditorTool.textBox ||
      widget.activeTool == EditorTool.latexBox;

  void _checkPointer(PointerEvent event) {
    widget.onPointerEraserStateChanged?.call(isEraserButtonPressed(event));
  }

  void _handlePointerDown(PointerDownEvent event) {
    _checkPointer(event);

    final docPos = widget.transformationController?.toScene(event.localPosition) ??
        event.localPosition;

    final isEraser = widget.activeTool == EditorTool.eraser ||
        isEraserButtonPressed(event);

    final isStylus = isStylusPointer(event);
    final canSelectElements = !isStylus && widget.activeTool == EditorTool.select;

    if (canSelectElements &&
        (event.buttons & kSecondaryMouseButton) == 0 &&
        widget.oneShotShape == null &&
        !widget.hasActiveTextSelection &&
        !isEraser) {
      if (isPointWithinSelectedBounds(
        widget.controller,
        docPos,
        selectedShapeId: _selectedShapeId,
        selectedStrokeId: _selectedStrokeId,
        selectedImageId: _selectedImageId,
        scale: canvasScaleFromController(widget.transformationController),
      )) {
        return;
      }

      final hitShape = widget.controller.hitTestShape(docPos, 24.0);
      if (hitShape != null) {
        _clearAllSelections(exceptShapeId: hitShape.id);
        return;
      }

      final hitStroke = widget.controller.hitTestStroke(docPos, 20.0);
      if (hitStroke != null) {
        _clearAllSelections(exceptStrokeId: hitStroke.id);
        return;
      }

      final hitTa = widget.controller.hitTestTextAnnotation(docPos, 6.0);
      if (hitTa != null) {
        _clearAllSelections(exceptTextId: hitTa.id);
        return;
      }

      _clearAllSelections();
    } else if (!canSelectElements) {
      if (isStylus || widget.activeTool == EditorTool.shape) {
        _clearAllSelections();
      }
    }
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (event.kind == PointerDeviceKind.touch) {
      return;
    }
    _checkPointer(event);
  }

  void _handlePointerUp(PointerUpEvent event) {
    if (event.kind != PointerDeviceKind.touch) {
      _checkPointer(event);
    }
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    if (event.kind != PointerDeviceKind.touch) {
      _checkPointer(event);
    }
  }

  @override
  void didUpdateWidget(covariant PdfEditorCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _pictureCache.invalidate();
    }
    if (widget.transformationController != oldWidget.transformationController) {
      oldWidget.transformationController?.removeListener(_onTransformationChanged);
      widget.transformationController?.addListener(_onTransformationChanged);
      _updateCullWindow(force: true);
    }
    if (widget.controller != oldWidget.controller ||
        widget.transformationController != oldWidget.transformationController) {
      _rebuildPaintListenables();
    }
  }

  @override
  void dispose() {
    widget.transformationController?.removeListener(_onTransformationChanged);
    _cullWindowNotifier.dispose();
    _pictureCache.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selectedStroke = widget.controller.findStrokeById(_selectedStrokeId);

    final hasWidgetAnnotations = widget.controller.shapes.isNotEmpty ||
        widget.controller.images.isNotEmpty ||
        widget.controller.textBoxes.isNotEmpty ||
        selectedStroke != null;

    Widget content = Stack(
      fit: StackFit.expand,
      children: [
        // 1a. Committed strokes & text annotations cached as per-page Pictures with frustum culling
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                isComplex: true,
                painter: SavedAnnotationsPainter(
                  repaint: _savedPaintListenable,
                  controller: widget.controller,
                  pictureCache: _pictureCache,
                  transformationController: widget.transformationController,
                  selectedStrokeId: _selectedStrokeId,
                  selectedTextAnnotationId: _selectedTextAnnotationId,
                  selectionColor: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          ),
        ),
        // 1b. Active in-progress stroke / shape preview layer (isolated 240Hz RepaintBoundary)
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: ActiveAnnotationPainter(
                  repaint: _activePaintListenable,
                  controller: widget.controller,
                  transformationController: widget.transformationController,
                  currentColor: widget.activeColor,
                  currentStrokeWidth: widget.activeStrokeWidth,
                  shapeType: widget.oneShotShape ?? widget.activeShape,
                  selectionColor: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          ),
        ),
        // 2-4. Interactive widget annotations with quantized viewport culling
        if (hasWidgetAnnotations)
          LayoutBuilder(
            builder: (context, constraints) {
              final nextSize = constraints.biggest;
              if (nextSize != _viewportSize && nextSize.isFinite) {
                _viewportSize = nextSize;
              }
              return AnimatedBuilder(
                animation: widget.transformationController ?? const AlwaysStoppedAnimation(null),
                builder: (context, child) {
                  final matrix = widget.transformationController?.value ?? Matrix4.identity();
                  return Transform(
                    transform: matrix,
                    alignment: Alignment.topLeft,
                    child: child,
                  );
                },
                child: ValueListenableBuilder<Rect?>(
                  valueListenable: _cullWindowNotifier,
                  builder: (context, cachedWindow, _) {
                    final cullWindow = _effectiveCullWindow(cachedWindow, _viewportSize);
                    return DocumentStack(
                      fit: StackFit.expand,
                      clipBehavior: Clip.none,
                      children: [
                        if (selectedStroke != null)
                          Positioned.fill(
                            child: ListenableBuilder(
                              listenable: widget.controller.savedLayerListenable,
                              builder: (context, _) => _buildSelectedStrokeOverlay(selectedStroke),
                            ),
                          ),
                        for (final shape in widget.controller.shapes)
                          if (_isShapeVisible(shape, cullWindow))
                            _buildShapeWidget(shape),
                        for (final img in widget.controller.images)
                          if (_isImageVisible(img, cullWindow))
                            Positioned(
                              key: ValueKey('img_pos_${img.id}'),
                              left: img.position.dx,
                              top: img.position.dy,
                              child: ImageCanvasItem(
                                key: ValueKey('img_${img.id}'),
                                image: img,
                                isSelected: widget.onSelectedImageChanged != null
                                    ? _selectedImageId == img.id
                                    : null,
                                transformationController: widget.transformationController,
                                onSelect: widget.onSelectedImageChanged != null
                                    ? () => _setSelectedImage(img.id)
                                    : null,
                                onDeselect: widget.onSelectedImageChanged != null
                                    ? () {
                                        if (_selectedImageId == img.id) {
                                          _setSelectedImage(null);
                                        }
                                      }
                                    : null,
                                onUpdate: (newPos, newW, newH) {
                                  img.position = newPos;
                                  img.width = newW;
                                  img.height = newH;
                                  widget.controller.updateImage(img);
                                },
                                onModificationCommitted: (oldPos, oldW, oldH) {
                                  widget.controller.recordImageModification(img, oldPos, oldW, oldH);
                                },
                                onDelete: () {
                                  if (_selectedImageId == img.id) {
                                    _setSelectedImage(null);
                                  }
                                  widget.controller.deleteImage(img.id);
                                },
                              ),
                            ),
                        for (final tb in widget.controller.textBoxes)
                          if (_isTextBoxVisible(tb, cullWindow))
                            Positioned(
                              key: ValueKey(tb.id),
                              left: tb.position.dx,
                              top: tb.position.dy,
                              child: TextBoxCanvasItem(
                                key: ValueKey('tb_${tb.id}'),
                                textBox: tb,
                                textBoxFont: widget.textBoxFont,
                                transformationController: widget.transformationController,
                                isEditing: widget.editingTextBoxId == tb.id,
                                onStartEditing: () => widget.onEditingTextBoxChanged?.call(tb.id),
                                onFinishEditing: () => widget.onEditingTextBoxChanged?.call(null),
                                onUpdate: (newText, newPos, newFontSize, newWidth) {
                                  tb.text = newText;
                                  tb.position = newPos;
                                  tb.fontSize = newFontSize;
                                  tb.width = newWidth;
                                  widget.controller.updateTextBox(tb);
                                },
                                onLayoutModificationCommitted: (oldPos, oldWidth) {
                                  widget.controller.recordTextBoxLayoutModification(tb, oldPos, oldWidth);
                                },
                                onDelete: () {
                                  if (widget.editingTextBoxId == tb.id) {
                                    widget.onEditingTextBoxChanged?.call(null);
                                  }
                                  widget.controller.deleteTextBox(tb.id);
                                },
                              ),
                            ),
                      ],
                    );
                  },
                ),
              );
            },
          ),
      ],
    );

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final Widget oneShotBanner = widget.oneShotShape == null
        ? const SizedBox.shrink()
        : Positioned(
            top: 12,
            left: 16,
            right: 16,
            child: Center(
              child: Material(
                type: MaterialType.transparency,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 7, 8, 7),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface.withValues(
                      alpha: isDark ? 0.94 : 0.97,
                    ),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(
                      color: theme.colorScheme.primary.withValues(
                        alpha: isDark ? 0.55 : 0.45,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(
                            alpha: isDark ? 0.22 : 0.12,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          widget.oneShotShape!.icon,
                          size: 16,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Flexible(
                        child: Text(
                          'Drag to draw ${widget.oneShotShape!.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Material(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.7),
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: widget.onCancelOneShotShape,
                          child: SizedBox(
                            width: 24,
                            height: 24,
                            child: Icon(
                              Icons.close_rounded,
                              size: 15,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );

    if ((widget.activeTool == EditorTool.textBox || widget.activeTool == EditorTool.latexBox) &&
        widget.oneShotShape == null) {
      return Listener(
        behavior: HitTestBehavior.translucent,
        onPointerHover: _checkPointer,
        onPointerDown: _checkPointer,
        onPointerUp: _handlePointerUp,
        onPointerCancel: _handlePointerCancel,
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapUp: (details) {
            final docPos = widget.transformationController?.toScene(details.localPosition) ??
                details.localPosition;
            if (widget.activeTool == EditorTool.latexBox) {
              widget.onAddLatexBoxRequested?.call(docPos);
            } else {
              widget.onAddTextBoxRequested(docPos);
            }
          },
          child: content,
        ),
      );
    }

    final Widget canvasDetector = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerHover: _checkPointer,
      onPointerDown: _handlePointerDown,
      onPointerMove: _handlePointerMove,
      onPointerUp: _handlePointerUp,
      onPointerCancel: _handlePointerCancel,
      child: RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        gestures: <Type, GestureRecognizerFactory>{
          StylusDrawingGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<StylusDrawingGestureRecognizer>(
            () => StylusDrawingGestureRecognizer(
              isDrawingMode: _isDrawingMode,
              activeTool: widget.activeTool,
              activeShape: widget.activeShape,
              activeColor: widget.activeColor,
              activeStrokeWidth: widget.activeStrokeWidth,
              currentPage: widget.currentPage,
              currentPageGetter: widget.currentPageGetter,
              controller: widget.controller,
              transformationController: widget.transformationController,
              oneShotShape: widget.oneShotShape,
              onOneShotShapeCompleted: widget.onOneShotShapeCompleted,
              onStylusDrawStarted: widget.onStylusDrawStarted,
              onShapeCompleted: widget.onShapeCompleted,
              selectedShapeId: _selectedShapeId,
              selectedStrokeId: _selectedStrokeId,
              selectedImageId: _selectedImageId,
            ),
            (instance) {
              instance.update(
                isDrawingMode: _isDrawingMode,
                activeTool: widget.activeTool,
                activeShape: widget.activeShape,
                activeColor: widget.activeColor,
                activeStrokeWidth: widget.activeStrokeWidth,
                currentPage: widget.currentPage,
                currentPageGetter: widget.currentPageGetter,
                controller: widget.controller,
                transformationController: widget.transformationController,
                oneShotShape: widget.oneShotShape,
                onOneShotShapeCompleted: widget.onOneShotShapeCompleted,
                onStylusDrawStarted: widget.onStylusDrawStarted,
                onShapeCompleted: widget.onShapeCompleted,
                selectedShapeId: _selectedShapeId,
                selectedStrokeId: _selectedStrokeId,
                selectedImageId: _selectedImageId,
              );
            },
          ),
        },
        child: content,
      ),
    );

    if (widget.oneShotShape == null) {
      return canvasDetector;
    }

    // Place the one-shot shape banner outside RawGestureDetector so its close button
    // wins the gesture arena cleanly without starting a shape underneath.
    return Stack(
      fit: StackFit.expand,
      children: [
        canvasDetector,
        oneShotBanner,
      ],
    );
  }

  Widget _buildShapeWidget(DrawnShape shape) {
    final bounds = paddedShapeBounds(shape);

    return Positioned(
      key: ValueKey('shape_${shape.id}'),
      left: bounds.left,
      top: bounds.top,
      width: bounds.width,
      height: bounds.height,
      child: ShapeCanvasItem(
        key: ValueKey('sw_${shape.id}'),
        shape: shape,
        isSelected: _selectedShapeId == shape.id,
        transformationController: widget.transformationController,
        onSelect: () => _setSelectedShape(shape.id),
        onDeselect: () {
          if (_selectedShapeId == shape.id) {
            _setSelectedShape(null);
          }
        },
        onUpdate: (newStart, newEnd) {
          shape.start = newStart;
          shape.end = newEnd;
          widget.controller.updateDrawnShape(shape);
        },
        onModificationCommitted: (oldStart, oldEnd) {
          widget.controller.recordShapeModification(shape, oldStart, oldEnd);
        },
        onDelete: () {
          if (_selectedShapeId == shape.id) {
            _setSelectedShape(null);
          }
          widget.controller.deleteDrawnShape(shape.id);
        },
      ),
    );
  }

  Widget _buildSelectedStrokeOverlay(DrawingStroke stroke) {
    if (!widget.controller.strokes.contains(stroke) || stroke.points.isEmpty) {
      return const SizedBox.shrink();
    }
    final bounds = paddedStrokeBounds(stroke);
    return DocumentStack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        Positioned(
          key: ValueKey('stroke_pos_${stroke.id}'),
          left: bounds.left,
          top: bounds.top,
          width: bounds.width,
          height: bounds.height,
          child: _SelectedStrokeDragItem(
            key: ValueKey('stroke_drag_${stroke.id}'),
            stroke: stroke,
            transformationController: widget.transformationController,
            onDragStart: () => widget.controller.beginStrokeDrag(stroke.id),
            onDragUpdate: widget.controller.updateStrokeDrag,
            onDragEnd: widget.controller.endStrokeDrag,
            onDragCancel: widget.controller.cancelStrokeDrag,
          ),
        ),
      ],
    );
  }
}

class _SelectedStrokeDragItem extends StatefulWidget {
  final DrawingStroke stroke;
  final TransformationController? transformationController;
  final VoidCallback onDragStart;
  final ValueChanged<Offset> onDragUpdate;
  final VoidCallback onDragEnd;
  final VoidCallback onDragCancel;

  const _SelectedStrokeDragItem({
    super.key,
    required this.stroke,
    this.transformationController,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onDragCancel,
  });

  @override
  State<_SelectedStrokeDragItem> createState() => _SelectedStrokeDragItemState();
}

class _SelectedStrokeDragItemState extends State<_SelectedStrokeDragItem> {
  Offset _totalDelta = Offset.zero;
  bool _dragging = false;

  double get _currentScale =>
      canvasScaleFromController(widget.transformationController);

  void _commitDrag() {
    if (!_dragging) return;
    _dragging = false;
    _totalDelta = Offset.zero;
    widget.onDragEnd();
  }

  @override
  void dispose() {
    if (_dragging) {
      _dragging = false;
      final onCancel = widget.onDragCancel;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        onCancel();
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TapRegion(
      groupId: kEditableElementRegionGroup,
      child: MouseRegion(
        cursor: SystemMouseCursors.move,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) {
            _totalDelta = Offset.zero;
            _dragging = true;
            widget.onDragStart();
          },
          onPanUpdate: (details) {
            if (!_dragging) return;
            final docDelta = details.delta / _currentScale;
            if (docDelta == Offset.zero) return;
            _totalDelta += docDelta;
            widget.onDragUpdate(_totalDelta);
          },
          onPanEnd: (_) => _commitDrag(),
          onPanCancel: _commitDrag,
        ),
      ),
    );
  }
}
