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
  final bool stylusOnlyMode;
  final bool isStylusDetected;
  final bool isHardwareButtonPressed;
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
  final VoidCallback? onStylusDetected;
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
    required this.stylusOnlyMode,
    this.isStylusDetected = false,
    this.isHardwareButtonPressed = false,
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
    this.onStylusDetected,
    this.onStylusDrawStarted,
    this.textBoxFont = AppFontFamily.sansSerif,
  });

  @override
  State<PdfEditorCanvas> createState() => _PdfEditorCanvasState();
}

class _CullWindowNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}

class _PdfEditorCanvasState extends State<PdfEditorCanvas> {
  late Listenable _savedPaintListenable;
  late Listenable _activePaintListenable;
  final SavedLayerPictureCache _pictureCache = SavedLayerPictureCache();
  final _CullWindowNotifier _cullNotifier = _CullWindowNotifier();
  Size _lastViewportSize = Size.zero;
  Rect? _cachedMountWindow;

  @override
  void initState() {
    super.initState();
    _rebuildPaintListenables();
    widget.transformationController?.addListener(_onTransformChangedForCulling);
  }

  Rect? _computeVisibleDocRect(Size viewportSize) {
    final tc = widget.transformationController;
    if (tc == null || viewportSize.width <= 0 || viewportSize.height <= 0) {
      return null;
    }
    final p1 = tc.toScene(Offset.zero);
    final p2 = tc.toScene(Offset(viewportSize.width, viewportSize.height));
    return Rect.fromPoints(p1, p2);
  }

  Rect _expandToMountWindow(Rect visibleDocRect) {
    final padX = math.max(320.0, visibleDocRect.width * 0.75);
    final padY = math.max(700.0, visibleDocRect.height * 1.15);
    return Rect.fromLTRB(
      visibleDocRect.left - padX,
      visibleDocRect.top - padY,
      visibleDocRect.right + padX,
      visibleDocRect.bottom + padY,
    );
  }

  void _onTransformChangedForCulling() {
    final visible = _computeVisibleDocRect(_lastViewportSize);
    if (visible == null) {
      if (_cachedMountWindow != null) {
        _cachedMountWindow = null;
        _cullNotifier.notify();
      }
      return;
    }
    final current = _cachedMountWindow;
    final preload = visible.inflate(120.0);
    final outOfBounds = current == null ||
        current.left > preload.left ||
        current.top > preload.top ||
        current.right < preload.right ||
        current.bottom < preload.bottom ||
        current.width > visible.width * 6.0 ||
        current.height > visible.height * 6.0;
    if (outOfBounds) {
      _cachedMountWindow = _expandToMountWindow(visible);
      _cullNotifier.notify();
    }
  }

  bool _isShapeInWindow(DrawnShape shape, Rect? window) {
    if (window == null || shape.id == _selectedShapeId) return true;
    final bounds = Rect.fromPoints(shape.start, shape.end).inflate(shape.strokeWidth + 48.0);
    return window.overlaps(bounds);
  }

  bool _isImageInWindow(DrawnImage img, Rect? window) {
    if (window == null || img.id == _selectedImageId) return true;
    final bounds = Rect.fromLTWH(
      img.position.dx,
      img.position.dy,
      math.max(1.0, img.width),
      math.max(1.0, img.height),
    ).inflate(48.0);
    return window.overlaps(bounds);
  }

  bool _isTextBoxInWindow(DrawnTextBox tb, Rect? window) {
    if (window == null || tb.id == widget.editingTextBoxId) return true;
    final estW = tb.width ?? (tb.text.length * tb.fontSize * 0.7).clamp(160.0, 800.0);
    final explicitLines = '\n'.allMatches(tb.text).length + 1;
    final wrappedLines = estW > 0 ? ((tb.text.length * tb.fontSize * 0.65) / estW).ceil() : 1;
    final totalLines = math.max(explicitLines, explicitLines + wrappedLines - 1);
    final estH = math.max(80.0, totalLines * tb.fontSize * 2.2 + 64.0);
    final bounds = Rect.fromLTWH(tb.position.dx, tb.position.dy, estW, estH).inflate(64.0);
    return window.overlaps(bounds);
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

  bool get _isDrawingMode =>
      widget.activeTool == EditorTool.pen ||
      widget.activeTool == EditorTool.shape ||
      widget.activeTool == EditorTool.eraser ||
      widget.activeTool == EditorTool.textBox ||
      widget.activeTool == EditorTool.latexBox;

  void _checkPointer(PointerEvent event) {
    if (isStylusPointer(event)) {
      widget.onStylusDetected?.call();
    }
    widget.onPointerEraserStateChanged?.call(isEraserButtonPressed(event));
  }

  void _handlePointerDown(PointerDownEvent event) {
    _checkPointer(event);

    final docPos = widget.transformationController?.toScene(event.localPosition) ??
        event.localPosition;

    final isEraser = widget.isHardwareButtonPressed ||
        widget.activeTool == EditorTool.eraser ||
        isEraserButtonPressed(event);

    final isStylus = isStylusPointer(event);

    final isFingerTouchMode = !isStylus &&
        (widget.isStylusDetected || widget.stylusOnlyMode || widget.activeTool == EditorTool.select);
    final canSelectElements = isFingerTouchMode || (!isStylus && widget.activeTool == EditorTool.select);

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
        _selectSingleElement(shapeId: hitShape.id);
        return;
      }

      final hitStroke = widget.controller.hitTestStroke(docPos, 20.0);
      if (hitStroke != null) {
        _selectSingleElement(strokeId: hitStroke.id);
        return;
      }

      final hitTa = widget.controller.hitTestTextAnnotation(docPos, 6.0);
      if (hitTa != null) {
        _selectSingleElement(textAnnotationId: hitTa.id);
        return;
      }

      _selectSingleElement();
    } else if (!canSelectElements) {
      if (isStylus || widget.activeTool == EditorTool.shape) {
        _selectSingleElement();
      }
    }
  }

  void _selectSingleElement({
    String? shapeId,
    String? strokeId,
    String? imageId,
    String? textAnnotationId,
  }) {
    if (_selectedShapeId != shapeId) {
      _setSelectedShape(shapeId);
    }
    if (_selectedStrokeId != strokeId) {
      _setSelectedStroke(strokeId);
    }
    if (_selectedImageId != imageId) {
      _setSelectedImage(imageId);
    }
    if (_selectedTextAnnotationId != textAnnotationId) {
      _setSelectedTextAnnotation(textAnnotationId);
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
      oldWidget.transformationController?.removeListener(_onTransformChangedForCulling);
      widget.transformationController?.addListener(_onTransformChangedForCulling);
      _cachedMountWindow = null;
    }
    if (widget.controller != oldWidget.controller ||
        widget.transformationController != oldWidget.transformationController) {
      _rebuildPaintListenables();
    }
  }

  @override
  void dispose() {
    widget.transformationController?.removeListener(_onTransformChangedForCulling);
    _cullNotifier.dispose();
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
                ),
              ),
            ),
          ),
        ),
        // 2-4. Interactive widget annotations (with hysteresis viewport culling)
        if (hasWidgetAnnotations)
          LayoutBuilder(
            builder: (context, constraints) {
              final viewSize = Size(constraints.maxWidth, constraints.maxHeight);
              if (_lastViewportSize != viewSize) {
                _lastViewportSize = viewSize;
                final visible = _computeVisibleDocRect(viewSize);
                _cachedMountWindow = visible != null ? _expandToMountWindow(visible) : null;
              } else if (_cachedMountWindow == null && widget.transformationController != null) {
                final visible = _computeVisibleDocRect(viewSize);
                if (visible != null) {
                  _cachedMountWindow = _expandToMountWindow(visible);
                }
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
                child: ListenableBuilder(
                  listenable: _cullNotifier,
                  builder: (context, _) {
                    final window = _cachedMountWindow;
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
                          if (_isShapeInWindow(shape, window)) _buildShapeWidget(shape),
                        for (final img in widget.controller.images)
                          if (_isImageInWindow(img, window))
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
                                  widget.controller.recordImageModification(
                                    img,
                                    oldPos,
                                    oldW,
                                    oldH,
                                  );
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
                          if (_isTextBoxInWindow(tb, window))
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
                                  widget.controller.recordTextBoxLayoutModification(
                                    tb,
                                    oldPos,
                                    oldWidth,
                                  );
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
                elevation: 0,
                color: theme.colorScheme.surface.withValues(alpha: isDark ? 0.94 : 0.97),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26),
                  side: BorderSide(
                    color: theme.colorScheme.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.65),
                    width: 1.0,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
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
                          'Drag with finger to draw ${widget.oneShotShape!.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onCancelOneShotShape,
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.close_rounded,
                            size: 15,
                            color: theme.colorScheme.onSurfaceVariant,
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
              stylusOnly: widget.stylusOnlyMode,
              isDrawingMode: _isDrawingMode,
              activeTool: widget.activeTool,
              activeShape: widget.activeShape,
              activeColor: widget.activeColor,
              activeStrokeWidth: widget.activeStrokeWidth,
              currentPage: widget.currentPage,
              currentPageGetter: widget.currentPageGetter,
              controller: widget.controller,
              transformationController: widget.transformationController,
              isHardwareButtonPressed: widget.isHardwareButtonPressed,
              oneShotShape: widget.oneShotShape,
              onOneShotShapeCompleted: widget.onOneShotShapeCompleted,
              onStylusDetected: widget.onStylusDetected,
              onStylusDrawStarted: widget.onStylusDrawStarted,
              onShapeCompleted: widget.onShapeCompleted,
              selectedShapeId: _selectedShapeId,
              selectedStrokeId: _selectedStrokeId,
              selectedImageId: _selectedImageId,
            ),
            (instance) {
              instance.update(
                stylusOnly: widget.stylusOnlyMode,
                isDrawingMode: _isDrawingMode,
                activeTool: widget.activeTool,
                activeShape: widget.activeShape,
                activeColor: widget.activeColor,
                activeStrokeWidth: widget.activeStrokeWidth,
                currentPage: widget.currentPage,
                currentPageGetter: widget.currentPageGetter,
                controller: widget.controller,
                transformationController: widget.transformationController,
                isHardwareButtonPressed: widget.isHardwareButtonPressed,
                oneShotShape: widget.oneShotShape,
                onOneShotShapeCompleted: widget.onOneShotShapeCompleted,
                onStylusDetected: widget.onStylusDetected,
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
            onDragCancel: () {
              if (mounted) {
                widget.controller.cancelStrokeDrag();
              }
            },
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
      final cancel = widget.onDragCancel;
      WidgetsBinding.instance.addPostFrameCallback((_) => cancel());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TapRegion(
      groupId: kEditableElementRegionGroup,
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
    );
  }
}
