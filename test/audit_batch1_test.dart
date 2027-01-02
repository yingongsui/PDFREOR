import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfreor/controllers/drawing_controller.dart';
import 'package:pdfreor/services/png_encoder.dart';

void main() {
  test('DrawingController redo/undo mid-drag cancels transient drag without throwing', () {
    final controller = DrawingController();
    controller.startStroke(const Offset(10, 10), 1.0, strokeWidth: 3.0);
    controller.addStrokePoint(const Offset(30, 30), 1.0, strokeWidth: 3.0);
    controller.endStroke(Colors.black, 3.0, 1);

    controller.undo();
    expect(controller.canRedo, isTrue);

    // Add a second stroke, begin dragging it, then invoke redo() mid-drag
    controller.startStroke(const Offset(50, 50), 1.0, strokeWidth: 3.0);
    controller.addStrokePoint(const Offset(70, 70), 1.0, strokeWidth: 3.0);
    controller.endStroke(Colors.red, 3.0, 1);
    final s2 = controller.strokes.last;

    // Create a redoable entry
    controller.startStroke(const Offset(90, 90), 1.0, strokeWidth: 3.0);
    controller.addStrokePoint(const Offset(110, 110), 1.0, strokeWidth: 3.0);
    controller.endStroke(Colors.blue, 3.0, 1);
    controller.undo();
    expect(controller.canRedo, isTrue);

    controller.beginStrokeDrag(s2.id);
    controller.updateStrokeDrag(const Offset(25, 15));
    expect(() => controller.redo(), returnsNormally);
    expect(controller.draggingStrokeId, isNull);
    expect(controller.draggingStrokeOffset, Offset.zero);
    // Unfinished drag was cancelled (s2 stayed at its original position)
    expect(s2.points.first.offset, const Offset(50, 50));
  });

  test('deleteStroke clears stale draggingStrokeId and draggingStrokeOffset', () {
    final controller = DrawingController();
    controller.startStroke(const Offset(10, 10), 1.0, strokeWidth: 3.0);
    controller.addStrokePoint(const Offset(40, 40), 1.0, strokeWidth: 3.0);
    controller.endStroke(Colors.green, 3.0, 1);
    final stroke = controller.strokes.first;

    controller.beginStrokeDrag(stroke.id);
    controller.updateStrokeDrag(const Offset(30, 20));
    controller.deleteStroke(stroke.id);
    expect(controller.draggingStrokeId, isNull);
    expect(controller.draggingStrokeOffset, Offset.zero);

    controller.undo();
    expect(controller.draggingStrokeId, isNull);
    expect(controller.draggingStrokeOffset, Offset.zero);
  });

  test('PngEncoder preserves multi-color image when second color has higher alpha', () {
    // 2x2 image: pixel (0,0) red a=200, pixel (1,0) blue a=255, bottom row transparent
    final raw = Uint8List.fromList([
      255, 0, 0, 200,   0, 0, 255, 255,
      0, 0, 0, 0,       0, 0, 0, 0,
    ]);
    final encoded = PngEncoder.encodeOptimizedPngIsolateSafe(
      rawStraightRgba: raw,
      width: 2,
      height: 2,
      logicalWidth: 2,
      logicalHeight: 2,
      cropTransparentMargins: true,
    );
    expect(encoded, isNotNull);
    // If mistakenly collapsed to a single solid color, colorType becomes 4 (Grayscale+Alpha) or uniform RGB.
    // Preserving distinct red and blue pixels requires RGBA (colorType == 6).
    expect(encoded!.colorType, 6);
  });
}
