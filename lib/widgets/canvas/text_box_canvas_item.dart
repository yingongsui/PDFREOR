import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import '../../models/editor_models.dart';
import '../../services/editor_settings_service.dart';
import 'canvas_item_shared.dart';

class _LatexQuickOperatorsStrip extends StatelessWidget {
  final Color accentColor;
  final ValueChanged<String> onInsert;

  const _LatexQuickOperatorsStrip({
    required this.accentColor,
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
          return Container(
            height: 52,
            margin: const EdgeInsets.only(bottom: 4),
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
                separatorBuilder: (_, _) => const SizedBox(width: 5),
                itemBuilder: (context, idx) {
                  final op = ops[idx];
                  return Tooltip(
                    message: op,
                    waitDuration: const Duration(milliseconds: 450),
                    child: InkWell(
                      canRequestFocus: false,
                      borderRadius: BorderRadius.circular(5),
                      onTap: () => onInsert(op),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: accentColor.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: accentColor.withValues(alpha: 0.22),
                            width: 1,
                          ),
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

  void _deleteFromToolbar() {
    if (_isDeleting) return;
    _isDeleting = true;
    _focusNode.unfocus();
    widget.onDelete();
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

  Widget _buildResizeHandle() {
    final tc = widget.transformationController;
    Widget buildPill(double scale) {
      final touchW = 48.0 / scale;
      final touchH = 56.0 / scale;
      return Positioned(
        right: -touchW * 0.5,
        top: 0,
        bottom: 0,
        child: Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) => _startLayoutDrag(),
            onPanUpdate: (details) {
              _width = math.max(80.0, _width + details.delta.dx / _currentScale);
              widget.onUpdate(
                widget.isEditing ? _textController.text : widget.textBox.text,
                _position,
                _fontSize,
                _width,
              );
            },
            onPanEnd: (_) => _commitLayoutDrag(),
            onPanCancel: _commitLayoutDrag,
            child: Container(
              width: touchW,
              height: touchH,
              alignment: Alignment.center,
              color: Colors.transparent,
              child: Container(
                width: 7.0 / scale,
                height: 28.0 / scale,
                decoration: BoxDecoration(
                  color: widget.isEditing
                      ? widget.textBox.color
                      : widget.textBox.color.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(4.0 / scale),
                  border: Border.all(
                    color: Colors.white,
                    width: math.max(1.0, 1.5 / scale),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black26,
                      blurRadius: 3,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (widget.isEditing && tc != null) {
      return ValueListenableBuilder<Matrix4>(
        valueListenable: tc,
        builder: (_, _, _) => buildPill(_currentScale),
      );
    }
    return buildPill(_currentScale);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isEditing) {
      final isLightInk = widget.textBox.color.computeLuminance() > 0.65;
      final cardBg = isLightInk
          ? const Color(0xFF1F2329).withValues(alpha: 0.96)
          : Colors.white.withValues(alpha: 0.96);
      final previewBg = isLightInk
          ? Colors.white.withValues(alpha: 0.06)
          : Colors.black.withValues(alpha: 0.04);
      final hintColor = isLightInk ? Colors.white54 : Colors.black38;
      final mutedColor = isLightInk ? Colors.white60 : Colors.black45;
      final editingWidth = widget.textBox.isLatex
          ? math.max(_width, 300.0)
          : _width;

      final textInput = Container(
        width: editingWidth,
        decoration: BoxDecoration(
          color: cardBg,
          border: Border.all(color: widget.textBox.color, width: 2.0),
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (_) => _startLayoutDrag(),
                  onPanUpdate: (details) {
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
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: widget.textBox.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.drag_indicator_rounded,
                          size: 13,
                          color: widget.textBox.color,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          'Drag',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: widget.textBox.color,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (widget.textBox.isLatex) ...[
                  const SizedBox(width: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: widget.textBox.color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.functions_rounded,
                          size: 12,
                          color: widget.textBox.color,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          'LaTeX',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: widget.textBox.color,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const Spacer(),
                Tooltip(
                  message: 'Delete',
                  child: InkWell(
                    canRequestFocus: false,
                    borderRadius: BorderRadius.circular(4),
                    onTap: _deleteFromToolbar,
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: Icon(
                        Icons.delete_outline_rounded,
                        size: 16,
                        color: mutedColor,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Tooltip(
                  message: 'Done',
                  child: InkWell(
                    canRequestFocus: false,
                    borderRadius: BorderRadius.circular(4),
                    onTap: _commitAndFinish,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: widget.textBox.color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: widget.textBox.color,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (widget.textBox.isLatex) ...[
              const SizedBox(height: 6),
              ValueListenableBuilder<String>(
                valueListenable: _latexTextNotifier,
                builder: (context, textValue, _) {
                  final raw = textValue.trim();
                  return Container(
                    constraints: const BoxConstraints(minHeight: 38),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: previewBg,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: widget.textBox.color.withValues(alpha: 0.25),
                        width: 1,
                      ),
                    ),
                    child: Center(
                      child: raw.isEmpty
                          ? Text(
                              'Preview',
                              style: TextStyle(
                                color: hintColor,
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                              ),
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
                                onErrorFallback: (_) => Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.info_outline_rounded,
                                      size: 14,
                                      color: Colors.amber.shade700,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Incomplete syntax',
                                      style: TextStyle(
                                        color: Colors.amber.shade700,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 6),
              _LatexQuickOperatorsStrip(
                accentColor: widget.textBox.color,
                onInsert: _insertOperator,
              ),
            ],
            const SizedBox(height: 4),
            TextField(
              controller: _textController,
              focusNode: _focusNode,
              autofocus: true,
              maxLines: null,
              autocorrect: !widget.textBox.isLatex,
              enableSuggestions: !widget.textBox.isLatex,
              textCapitalization: widget.textBox.isLatex
                  ? TextCapitalization.none
                  : TextCapitalization.sentences,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              cursorColor: widget.textBox.color,
              style: TextStyle(
                color: widget.textBox.color,
                fontSize: widget.textBox.isLatex
                    ? math.max(13.0, _fontSize * 0.85)
                    : _fontSize,
                fontWeight: FontWeight.w600,
                height: 1.3,
                fontFamily: widget.textBox.isLatex
                    ? 'monospace'
                    : widget.textBoxFont.cssFontFamily,
              ),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 4),
                border: InputBorder.none,
                hintText: widget.textBox.isLatex
                    ? r'Type LaTeX (e.g. \frac{a}{b})'
                    : 'Type text...',
                hintStyle: TextStyle(
                  color: hintColor,
                  fontSize: widget.textBox.isLatex
                      ? math.max(12.0, _fontSize * 0.78)
                      : _fontSize,
                ),
              ),
              onChanged: (val) {
                widget.onUpdate(val, _position, _fontSize, _width);
              },
            ),
          ],
        ),
      );

      return TapRegion(
        groupId: kEditableElementRegionGroup,
        onTapOutside: (_) => _commitAndFinish(),
        child: Material(
          color: Colors.transparent,
          elevation: 0,
          child: DocumentStack(
            clipBehavior: Clip.none,
            children: [textInput, _buildResizeHandle()],
          ),
        ),
      );
    }

    if (widget.textBox.text.isEmpty) {
      return const SizedBox.shrink();
    }

    final displayedWidget = Container(
      width: _width,
      padding: EdgeInsets.symmetric(horizontal: 6, vertical: widget.textBox.isLatex ? 4.8 : 3.6),
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: widget.textBox.color.withValues(alpha: 0.3),
          width: 1.0,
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
                  fontFamily: widget.textBoxFont.cssFontFamily,
                ),
              ),
            ),
    );

    final textContent = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onStartEditing,
      onPanStart: (_) => _startLayoutDrag(),
      onPanUpdate: (details) {
        _position += details.delta / _currentScale;
        widget.onUpdate(widget.textBox.text, _position, _fontSize, _width);
      },
      onPanEnd: (_) => _commitLayoutDrag(),
      onPanCancel: _commitLayoutDrag,
      child: displayedWidget,
    );

    return DocumentStack(
      clipBehavior: Clip.none,
      children: [textContent, _buildResizeHandle()],
    );
  }
}
