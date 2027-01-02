import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import '../../models/editor_models.dart';
import '../../services/editor_settings_service.dart';
import 'canvas_item_shared.dart';

class _LatexQuickOperatorsStrip extends StatelessWidget {
  final Color accentColor;
  final Color chipColor;
  final ValueChanged<String> onInsert;

  const _LatexQuickOperatorsStrip({
    required this.accentColor,
    required this.chipColor,
    required this.onInsert,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: ValueListenableBuilder<EditorSettings>(
        valueListenable: EditorSettingsService.settingsNotifier,
        builder: (context, settings, _) {
          final ops = settings.latexQuickOperators;
          if (ops.isEmpty) return const SizedBox.shrink();
          return SizedBox(
            height: 46,
            child: ShaderMask(
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Colors.transparent,
                  Colors.white,
                  Colors.white,
                  Colors.transparent,
                ],
                stops: [0.0, 0.03, 0.94, 1.0],
              ).createShader(rect),
              blendMode: BlendMode.dstIn,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 2),
                itemCount: ops.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, idx) {
                  final op = ops[idx];
                  return Tooltip(
                    message: op,
                    waitDuration: const Duration(milliseconds: 450),
                    child: InkWell(
                      canRequestFocus: false,
                      borderRadius: BorderRadius.circular(9),
                      onTap: () => onInsert(op),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: chipColor,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        alignment: Alignment.center,
                        child: Math.tex(
                          op,
                          textStyle: TextStyle(fontSize: 13, color: accentColor),
                          mathStyle: MathStyle.display,
                          onErrorFallback: (_) => Text(
                            op,
                            style: TextStyle(fontSize: 11, color: accentColor),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class TextBoxCanvasItem extends StatefulWidget {
  final DrawnTextBox textBox;
  final AppFontFamily textBoxFont;
  final TransformationController? transformationController;
  final bool isEditing;
  final VoidCallback onStartEditing;
  final VoidCallback onFinishEditing;
  final void Function(
    String newText,
    Offset newPosition,
    double newFontSize,
    double newWidth,
  ) onUpdate;
  final void Function(Offset oldPosition, double? oldWidth)
      onLayoutModificationCommitted;
  final VoidCallback onDelete;

  const TextBoxCanvasItem({
    super.key,
    required this.textBox,
    this.textBoxFont = AppFontFamily.sansSerif,
    this.transformationController,
    required this.isEditing,
    required this.onStartEditing,
    required this.onFinishEditing,
    required this.onUpdate,
    required this.onLayoutModificationCommitted,
    required this.onDelete,
  });

  @override
  State<TextBoxCanvasItem> createState() => _TextBoxCanvasItemState();
}

class _TextBoxCanvasItemState extends State<TextBoxCanvasItem> {
  late Offset _position;
  late TextEditingController _textController;
  late ValueNotifier<String> _latexTextNotifier;
  late FocusNode _focusNode;
  late double _fontSize;
  late double _width;
  bool _isDeleting = false;
  bool _isResizing = false;

  Offset? _dragOrigPosition;
  double? _dragOrigWidth;

  double get _currentScale =>
      canvasScaleFromController(widget.transformationController);

  void _syncLatexTextNotifier() {
    if (_latexTextNotifier.value != _textController.text) {
      _latexTextNotifier.value = _textController.text;
    }
  }

  @override
  void initState() {
    super.initState();
    _position = widget.textBox.position;
    _fontSize = widget.textBox.fontSize;
    _width = widget.textBox.width ?? (widget.textBox.isLatex ? 250.0 : 220.0);
    _textController = TextEditingController(text: widget.textBox.text);
    _latexTextNotifier = ValueNotifier<String>(widget.textBox.text);
    _textController.addListener(_syncLatexTextNotifier);
    _focusNode = FocusNode();
  }

  /// Inserts [op] at the current selection with smart brace/placeholder
  /// cursor positioning and selection wrapping for templates like `\frac{a}{b}`.
  void _insertOperator(String op) {
    final text = _textController.text;
    final selection = _textController.selection;
    final int start = selection.isValid ? selection.start : text.length;
    final int end = selection.isValid ? selection.end : text.length;
    final selected = text.substring(start, end);

    String inserted = op;
    TextSelection nextSelection;

    final firstOpen = op.indexOf('{');
    final firstClose = firstOpen != -1 ? op.indexOf('}', firstOpen + 1) : -1;

    if (selected.isNotEmpty && firstOpen != -1 && firstClose != -1) {
      inserted =
          '${op.substring(0, firstOpen + 1)}$selected${op.substring(firstClose)}';
      final afterFirstClose = firstOpen + 1 + selected.length + 1;
      final secondOpen = inserted.indexOf('{', afterFirstClose);
      final secondClose =
          secondOpen != -1 ? inserted.indexOf('}', secondOpen + 1) : -1;
      if (secondOpen != -1 && secondClose > secondOpen + 1) {
        nextSelection = TextSelection(
          baseOffset: start + secondOpen + 1,
          extentOffset: start + secondClose,
        );
      } else {
        nextSelection = TextSelection.collapsed(
          offset: start + inserted.length,
        );
      }
    } else if (firstOpen != -1 && firstClose != -1) {
      if (firstClose == firstOpen + 1) {
        nextSelection = TextSelection.collapsed(offset: start + firstOpen + 1);
      } else {
        nextSelection = TextSelection(
          baseOffset: start + firstOpen + 1,
          extentOffset: start + firstClose,
        );
      }
    } else {
      nextSelection = TextSelection.collapsed(offset: start + inserted.length);
    }

    final newText = text.replaceRange(start, end, inserted);
    _textController.value = TextEditingValue(
      text: newText,
      selection: nextSelection,
    );
    if (!_focusNode.hasFocus) {
      _focusNode.requestFocus();
    }

    widget.onUpdate(newText, _position, _fontSize, _width);
  }

  void _startLayoutDrag() {
    _dragOrigPosition = _position;
    _dragOrigWidth = widget.textBox.width ?? _width;
  }

  void _commitLayoutDrag() {
    if (_dragOrigPosition != null) {
      widget.onLayoutModificationCommitted(_dragOrigPosition!, _dragOrigWidth);
    }
    _dragOrigPosition = null;
    _dragOrigWidth = null;
  }

  void _commitAndFinish() {
    if (_isDeleting || !widget.isEditing) return;
    final text = _textController.text.trim();
    if (text.isEmpty) {
      _isDeleting = true;
      _focusNode.unfocus();
      widget.onDelete();
    } else {
      widget.onUpdate(text, _position, _fontSize, _width);
      _focusNode.unfocus();
      widget.onFinishEditing();
    }
  }

  @override
  void didUpdateWidget(covariant TextBoxCanvasItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.textBox.id != widget.textBox.id) {
      _isDeleting = false;
    }
    _position = widget.textBox.position;
    _fontSize = widget.textBox.fontSize;
    if (widget.textBox.width != null) {
      _width = widget.textBox.width!;
    }
    if ((!widget.isEditing || oldWidget.textBox.id != widget.textBox.id) &&
        _textController.text != widget.textBox.text) {
      _textController.text = widget.textBox.text;
    }
    if (oldWidget.isEditing && !widget.isEditing && !_isDeleting) {
      final text = _textController.text.trim();
      if (text.isEmpty) {
        _isDeleting = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onDelete();
        });
      } else {
        final nextPos = _position;
        final nextFontSize = _fontSize;
        final nextWidth = _width;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            widget.onUpdate(text, nextPos, nextFontSize, nextWidth);
          }
        });
      }
    }
    if (!oldWidget.isEditing && widget.isEditing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _textController.removeListener(_syncLatexTextNotifier);
    _latexTextNotifier.dispose();
    _focusNode.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _setResizing(bool value) {
    if (_isResizing == value || !mounted) return;
    setState(() => _isResizing = value);
  }

  Widget _buildResizeHandle({
    required bool isScreenSpace,
    required double docScale,
    required double borderWidth,
  }) {
    final visualScale = isScreenSpace ? 1.0 : docScale;
    final touchW = 48.0 / visualScale;
    final touchH = 56.0 / visualScale;
    final activeColor = Theme.of(context).colorScheme.primary;
    final isDarkCard = isScreenSpace && widget.textBox.color.computeLuminance() > 0.65;
    final haloColor = (isDarkCard ? Colors.black : Colors.white).withValues(alpha: 0.85);
    Widget handle = MouseRegion(
      cursor: SystemMouseCursors.resizeLeftRight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) {
          _startLayoutDrag();
          _setResizing(true);
        },
        onPanUpdate: (details) {
          // Inside Transform.scale(1/scale) (editing mode), details.delta is
          // in screen pixels and must be divided by scale to get doc units.
          // Directly in document space (finished mode), details.delta is
          // already transformed into doc units by Flutter's GestureRecognizer.
          final deltaDocX =
              isScreenSpace ? details.delta.dx / _currentScale : details.delta.dx;
          _width = math.max(80.0, _width + deltaDocX);
          widget.onUpdate(
            widget.isEditing ? _textController.text : widget.textBox.text,
            _position,
            _fontSize,
            _width,
          );
        },
        onPanEnd: (_) {
          _setResizing(false);
          _commitLayoutDrag();
        },
        onPanCancel: () {
          _setResizing(false);
          _commitLayoutDrag();
        },
        child: Container(
          width: touchW,
          constraints: BoxConstraints(minHeight: touchH),
          alignment: Alignment.center,
          color: Colors.transparent,
          child: AnimatedOpacity(
            opacity: _isResizing ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 100),
            child: CustomPaint(
              size: Size(28.0 / visualScale, 16.0 / visualScale),
              painter: _ResizeChevronsPainter(
                color: activeColor,
                haloColor: haloColor,
                scale: visualScale,
              ),
            ),
          ),
        ),
      ),
    );
    if (isScreenSpace) {
      handle = TapRegion(
        groupId: kEditableElementRegionGroup,
        child: handle,
      );
    }
    return Positioned(
      right: -touchW * 0.5 + borderWidth * 0.5,
      top: 0,
      bottom: 0,
      child: handle,
    );
  }

  Widget _buildEditingCard(double scale) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final isLightInk = widget.textBox.color.computeLuminance() > 0.65;
    final isLatex = widget.textBox.isLatex;

    final cardBg = isLightInk
        ? const Color(0xFF1B1F26).withValues(alpha: 0.96)
        : Colors.white.withValues(alpha: 0.97);
    final subSurface = isLightInk
        ? Colors.white.withValues(alpha: 0.07)
        : const Color(0xFFF3F6FA);
    final chipBg = isLightInk
        ? primary.withValues(alpha: 0.16)
        : primary.withValues(alpha: 0.09);
    final mutedText = isLightInk ? Colors.white54 : const Color(0xFF64748B);
    final gripColor = isLightInk
        ? Colors.white.withValues(alpha: 0.28)
        : const Color(0xFF94A3B8).withValues(alpha: 0.45);
    final cardBorderWidth = _isResizing ? 1.6 : 1.2;
    final cardBorderColor = _isResizing
        ? primary
        : primary.withValues(alpha: isLightInk ? 0.55 : 0.45);
    final chipTextColor = isLightInk
        ? Color.lerp(primary, Colors.white, 0.35)!
        : primary;
    final warningColor =
        isLightInk ? const Color(0xFFFBBF24) : const Color(0xFFD97706);

    // Match the on-screen width of the annotation box while keeping a
    // comfortable minimum width in logical screen pixels for editing UI.
    final minEditWidth = isLatex ? 300.0 : 180.0;
    final editingWidth = math.max(_width * scale, minEditWidth);

    final activeFont = isLatex ? AppFontFamily.monospace : widget.textBoxFont;

    final textFieldWidget = TextField(
      controller: _textController,
      focusNode: _focusNode,
      autofocus: true,
      maxLines: null,
      autocorrect: !isLatex,
      enableSuggestions: !isLatex,
      textCapitalization: isLatex
          ? TextCapitalization.none
          : TextCapitalization.sentences,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      cursorColor: widget.textBox.color,
      style: TextStyle(
        color: widget.textBox.color,
        fontSize: isLatex
            ? math.max(13.0, _fontSize * 0.85)
            : _fontSize,
        fontWeight: isLatex ? FontWeight.w500 : FontWeight.w600,
        height: 1.32,
        fontFamily: activeFont.fontFamily,
        fontFamilyFallback: activeFont.fontFamilyFallback,
      ),
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 2),
        border: InputBorder.none,
        hintText: isLatex
            ? r'Type LaTeX (e.g. \frac{a}{b})'
            : 'Type text...',
        hintStyle: TextStyle(
          color: mutedText,
          fontSize: isLatex
              ? math.max(12.0, _fontSize * 0.78)
              : _fontSize,
          fontWeight: FontWeight.w400,
        ),
      ),
      onChanged: (val) {
        widget.onUpdate(val, _position, _fontSize, _width);
      },
    );

    final textInput = Container(
      width: editingWidth,
      decoration: BoxDecoration(
        color: cardBg,
        border: Border.all(
          color: cardBorderColor,
          width: cardBorderWidth,
        ),
        borderRadius: BorderRadius.circular(isLatex ? 16 : 14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isLightInk ? 0.30 : 0.12),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: isLightInk ? 0.14 : 0.05),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(
        12,
        6,
        16,
        isLatex ? 12 : 10,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Entire top header acts as the drag handle.
          MouseRegion(
            cursor: SystemMouseCursors.move,
            child: GestureDetector(
              key: const ValueKey('text_box_drag_handle'),
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => _startLayoutDrag(),
              onPanUpdate: (details) {
                // Inside Transform.scale(1/scale), details.delta is in screen
                // pixels; divide by current scale to move in doc space 1:1.
                _position += details.delta / _currentScale;
                widget.onUpdate(
                  _textController.text,
                  _position,
                  _fontSize,
                  _width,
                );
              },
              onPanEnd: (_) => _commitLayoutDrag(),
              onPanCancel: _commitLayoutDrag,
              child: Padding(
                padding: EdgeInsets.only(top: 2, bottom: isLatex ? 8 : 6),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 34,
                      height: 4,
                      decoration: BoxDecoration(
                        color: gripColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    if (isLatex)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: chipBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.functions_rounded,
                                size: 12,
                                color: chipTextColor,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                'LaTeX',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: chipTextColor,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (isLatex) ...[
            ValueListenableBuilder<String>(
              valueListenable: _latexTextNotifier,
              builder: (context, textValue, _) {
                final raw = textValue.trim();
                return Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: subSurface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Center(
                    child: raw.isEmpty
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.functions_rounded,
                                size: 14,
                                color: mutedText.withValues(alpha: 0.7),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Preview',
                                style: TextStyle(
                                  color: mutedText,
                                  fontSize: 12,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                          )
                        : SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Math.tex(
                              textValue,
                              textStyle: TextStyle(
                                color: widget.textBox.color,
                                fontSize: _fontSize,
                              ),
                              mathStyle: MathStyle.display,
                              onErrorFallback: (_) => Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: warningColor.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.info_outline_rounded,
                                      size: 13,
                                      color: warningColor,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Incomplete syntax',
                                      style: TextStyle(
                                        color: warningColor,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            _LatexQuickOperatorsStrip(
              accentColor: chipTextColor,
              chipColor: chipBg,
              onInsert: _insertOperator,
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: subSurface,
                borderRadius: BorderRadius.circular(10),
              ),
              child: textFieldWidget,
            ),
          ] else
            textFieldWidget,
        ],
      ),
    );

    return Transform.scale(
      scale: 1.0 / scale,
      alignment: Alignment.topLeft,
      child: DocumentStack(
        clipBehavior: Clip.none,
        children: [
          TapRegion(
            groupId: kEditableElementRegionGroup,
            onTapOutside: (_) => _commitAndFinish(),
            child: Material(
              color: Colors.transparent,
              elevation: 0,
              child: textInput,
            ),
          ),
          _buildResizeHandle(
            isScreenSpace: true,
            docScale: scale,
            borderWidth: cardBorderWidth,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isEditing) {
      final tc = widget.transformationController;
      if (tc != null) {
        return ValueListenableBuilder<Matrix4>(
          valueListenable: tc,
          builder: (_, _, _) => _buildEditingCard(_currentScale),
        );
      }
      return _buildEditingCard(1.0);
    }

    if (widget.textBox.text.isEmpty) {
      return const SizedBox.shrink();
    }

    final scale = _currentScale;
    final activeBorderColor = Theme.of(context).colorScheme.primary;
    final borderWidth = _isResizing ? math.max(1.0, 1.5 / scale) : 1.0;
    final displayedWidget = Container(
      width: _width,
      padding: EdgeInsets.symmetric(
        horizontal: 6,
        vertical: widget.textBox.isLatex ? 4.8 : 3.6,
      ),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: _isResizing
              ? activeBorderColor
              : widget.textBox.color.withValues(alpha: 0.3),
          width: borderWidth,
        ),
      ),
      child: widget.textBox.isLatex
          ? FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.center,
              child: Center(
                heightFactor: 1.2,
                child: Math.tex(
                  widget.textBox.text,
                  textStyle: TextStyle(
                    color: widget.textBox.color,
                    fontSize: widget.textBox.fontSize,
                  ),
                  mathStyle: MathStyle.display,
                  onErrorFallback: (err) => Text(
                    widget.textBox.text,
                    style: TextStyle(
                      color: widget.textBox.color,
                      fontSize: widget.textBox.fontSize,
                    ),
                  ),
                ),
              ),
            )
          : Align(
              alignment: Alignment.centerLeft,
              heightFactor: 1.2,
              child: Text(
                widget.textBox.text,
                softWrap: true,
                style: TextStyle(
                  color: widget.textBox.color,
                  fontSize: widget.textBox.fontSize,
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                  fontFamily: widget.textBoxFont.fontFamily,
                  fontFamilyFallback: widget.textBoxFont.fontFamilyFallback,
                ),
              ),
            ),
    );

    final textContent = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onStartEditing,
      onPanStart: (_) => _startLayoutDrag(),
      onPanUpdate: (details) {
        // Directly in document space; details.delta is already in doc units.
        _position += details.delta;
        widget.onUpdate(widget.textBox.text, _position, _fontSize, _width);
      },
      onPanEnd: (_) => _commitLayoutDrag(),
      onPanCancel: _commitLayoutDrag,
      child: displayedWidget,
    );

    return DocumentStack(
      clipBehavior: Clip.none,
      children: [
        textContent,
        _buildResizeHandle(
          isScreenSpace: false,
          docScale: scale,
          borderWidth: borderWidth,
        ),
      ],
    );
  }
}

/// Draws a crisp symmetrical `<   >` chevron pair straddling the box's right
/// border so the border itself forms the center `|` of a `<|>` resize cue.
class _ResizeChevronsPainter extends CustomPainter {
  final Color color;
  final Color haloColor;
  final double scale;

  const _ResizeChevronsPainter({
    required this.color,
    required this.haloColor,
    required this.scale,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.5;
    final cy = size.height * 0.5;
    final gap = 5.5 / scale;
    final armX = 4.5 / scale;
    final armY = 5.0 / scale;

    final path = Path()
      // Left chevron `<`
      ..moveTo(cx - gap, cy - armY)
      ..lineTo(cx - gap - armX, cy)
      ..lineTo(cx - gap, cy + armY)
      // Right chevron `>`
      ..moveTo(cx + gap, cy - armY)
      ..lineTo(cx + gap + armX, cy)
      ..lineTo(cx + gap, cy + armY);

    final haloPaint = Paint()
      ..color = haloColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0 / scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fgPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 / scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(path, haloPaint);
    canvas.drawPath(path, fgPaint);
  }

  @override
  bool shouldRepaint(covariant _ResizeChevronsPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.haloColor != haloColor ||
        oldDelegate.scale != scale;
  }
}
