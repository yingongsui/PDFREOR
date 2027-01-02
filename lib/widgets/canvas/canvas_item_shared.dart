import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

/// TapRegion group id shared by editable elements and the top property bar.
const String kEditableElementRegionGroup = 'EditableElementRegionGroup';

/// Reads the clamped 2D zoom scale from an optional [TransformationController].
/// Uses the X/Y basis vector lengths directly rather than `getMaxScaleOnAxis()`
/// so matrices with z=1.0 still report zoom-out scales (< 1.0) accurately.
double canvasScaleFromController(TransformationController? controller) {
  final matrix = controller?.value;
  if (matrix == null) return 1.0;
  final s = matrix.storage;
  final scaleX = math.sqrt(s[0] * s[0] + s[1] * s[1]);
  final scaleY = math.sqrt(s[4] * s[4] + s[5] * s[5]);
  final scale = math.max(scaleX, scaleY);
  return (scale > 0 ? scale : 1.0).clamp(0.2, 8.0);
}

/// A Stack that does not reject hit-testing based on its own box size.
/// Required both for document-space overlays (where pages extend far beyond
/// viewport dimensions) and for item stacks with handles extending outside bounds.
class DocumentStack extends Stack {
  const DocumentStack({
    super.key,
    super.alignment = AlignmentDirectional.topStart,
    super.textDirection,
    super.fit = StackFit.loose,
    super.clipBehavior = Clip.none,
    super.children = const <Widget>[],
  });

  @override
  RenderDocumentStack createRenderObject(BuildContext context) {
    return RenderDocumentStack(
      alignment: alignment,
      textDirection: textDirection ?? Directionality.maybeOf(context),
      fit: fit,
      clipBehavior: clipBehavior,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderDocumentStack renderObject,
  ) {
    renderObject
      ..alignment = alignment
      ..textDirection = textDirection ?? Directionality.maybeOf(context)
      ..fit = fit
      ..clipBehavior = clipBehavior;
  }
}

class RenderDocumentStack extends RenderStack {
  RenderDocumentStack({
    super.alignment,
    super.textDirection,
    super.fit = StackFit.loose,
    super.clipBehavior = Clip.none,
  });

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (hitTestChildren(result, position: position) || hitTestSelf(position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }
}

class CanvasDragHandle extends StatelessWidget {
  final Offset position;
  final double touchSize;
  final double visualSize;
  final double borderWidth;
  final Object? tapRegionGroupId;
  final void Function(DragStartDetails details)? onPanStart;
  final void Function(DragUpdateDetails details) onPanUpdate;
  final VoidCallback? onPanEnd;

  const CanvasDragHandle({
    super.key,
    required this.position,
    required this.touchSize,
    required this.visualSize,
    required this.borderWidth,
    this.tapRegionGroupId,
    this.onPanStart,
    required this.onPanUpdate,
    this.onPanEnd,
  });

  @override
  Widget build(BuildContext context) {
    Widget gesture = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: onPanStart,
      onPanUpdate: onPanUpdate,
      onPanEnd: (_) => onPanEnd?.call(),
      onPanCancel: () => onPanEnd?.call(),
      child: Container(
        width: touchSize,
        height: touchSize,
        alignment: Alignment.center,
        color: Colors.transparent,
        child: Container(
          width: visualSize,
          height: visualSize,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(
              color: Theme.of(context).colorScheme.primary,
              width: math.max(1.5, borderWidth),
            ),
            boxShadow: const [
              BoxShadow(
                color: Colors.black26,
                blurRadius: 3.0,
                offset: Offset(0, 1),
              ),
            ],
          ),
        ),
      ),
    );

    if (tapRegionGroupId != null) {
      gesture = TapRegion(
        groupId: tapRegionGroupId,
        child: gesture,
      );
    }

    return Positioned(
      left: position.dx - touchSize / 2,
      top: position.dy - touchSize / 2,
      child: gesture,
    );
  }
}
