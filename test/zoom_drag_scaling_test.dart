import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfreor/models/editor_models.dart';
import 'package:pdfreor/services/png_encoder.dart';
import 'package:pdfreor/widgets/canvas/stylus_drawing_gesture_recognizer.dart';
import 'package:pdfreor/widgets/pdf_canvas_items.dart';

Uint8List _createTestPngBytes() {
  final rgba = Uint8List.fromList([
    0x1E, 0x90, 0xFF, 0xFF, 0x1E, 0x90, 0xFF, 0xFF,
    0x1E, 0x90, 0xFF, 0xFF, 0x1E, 0x90, 0xFF, 0xFF,
  ]);
  final payload = PngEncoder.encodeCompactAlphaPngIsolateSafe(
    rawRgba: rgba,
    width: 2,
    height: 2,
    logicalWidth: 2,
    logicalHeight: 2,
    colorR: 0x1E,
    colorG: 0x90,
    colorB: 0xFF,
  );
  return payload!.bytes;
}

Widget _wrapZoomed({
  required TransformationController tc,
  required Widget child,
}) {
  return MaterialApp(
    home: Scaffold(
      body: SizedBox(
        width: 1200,
        height: 900,
        child: ValueListenableBuilder<Matrix4>(
          valueListenable: tc,
          builder: (_, matrix, c) => Transform(
            transform: matrix,
            alignment: Alignment.topLeft,
            child: c,
          ),
          child: DocumentStack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [child],
          ),
        ),
      ),
    ),
  );
}

void main() {
  final testPngBytes = _createTestPngBytes();

  test('canvasScaleFromController clamps to pdfrx maxScale 8.0', () {
    final tc = TransformationController(Matrix4.diagonal3Values(7.5, 7.5, 1.0));
    expect(canvasScaleFromController(tc), closeTo(7.5, 1e-6));

    tc.value = Matrix4.diagonal3Values(12.0, 12.0, 1.0);
    expect(canvasScaleFromController(tc), 8.0);

    // Even when z=1.0, zoom-out X/Y scale must be read accurately.
    tc.value = Matrix4.diagonal3Values(0.5, 0.5, 1.0);
    expect(canvasScaleFromController(tc), closeTo(0.5, 1e-6));

    tc.value = Matrix4.diagonal3Values(0.05, 0.05, 1.0);
    expect(canvasScaleFromController(tc), 0.2);
    tc.dispose();
  });

  for (final scale in [2.0, 0.5]) {
    testWidgets(
      'Editing LaTeX box stays unscaled and drags/resizes 1:1 at scale=$scale',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final tc = TransformationController(
          Matrix4.diagonal3Values(scale, scale, 1.0),
        );
        addTearDown(tc.dispose);

        final box = DrawnTextBox(
          id: 'tb_edit_$scale',
          text: r'\frac{a}{b}',
          position: const Offset(100, 100),
          color: const Color(0xFF1976D2),
          fontSize: 18.0,
          pageNumber: 1,
          width: 400.0,
          isLatex: true,
        );

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              return _wrapZoomed(
                tc: tc,
                child: Positioned(
                  left: box.position.dx,
                  top: box.position.dy,
                  child: TextBoxCanvasItem(
                    textBox: box,
                    transformationController: tc,
                    isEditing: true,
                    onStartEditing: () {},
                    onFinishEditing: () {},
                    onUpdate: (t, pos, fs, w) {
                      setState(() {
                        box.text = t;
                        box.position = pos;
                        box.fontSize = fs;
                        box.width = w;
                      });
                    },
                    onLayoutModificationCommitted: (_, _) {},
                    onDelete: () {},
                  ),
                ),
              );
            },
          ),
        );
        await tester.pump();

        // 1. Verify editing chrome stays constant screen size regardless of scale.
        final dragBadgeRect =
            tester.getRect(find.byKey(const ValueKey('text_box_drag_handle')));
        final startScreenTopLeft =
            MatrixUtils.transformPoint(tc.value, box.position);
        expect(dragBadgeRect.topLeft.dx - startScreenTopLeft.dx, lessThan(40));
        expect(dragBadgeRect.height, inInclusiveRange(12.0, 42.0));

        // Expected visual card width on screen: max(width * scale, 300.0).
        final expectedScreenWidth =
            (box.width! * scale) < 300.0 ? 300.0 : (box.width! * scale);
        final dragStartPos = box.position;
        final dragGesture = await tester.startGesture(dragBadgeRect.center);
        // First move exceeds kTouchSlop and accepts pan.
        await dragGesture.moveBy(const Offset(24, 0));
        await tester.pump();
        final posAfterAccept = box.position;
        await dragGesture.moveBy(const Offset(60, 40));
        await tester.pump();
        await dragGesture.up();
        await tester.pump();

        final moveDeltaDoc = box.position - posAfterAccept;
        expect(moveDeltaDoc.dx, closeTo(60.0 / scale, 0.5));
        expect(moveDeltaDoc.dy, closeTo(40.0 / scale, 0.5));
        expect((box.position - dragStartPos).dx, greaterThan(0));

        // 2. Verify resize handle on the right edge resizes 1:1 with finger.
        final updatedScreenOrigin =
            MatrixUtils.transformPoint(tc.value, box.position);
        final cardContainer = find.descendant(
          of: find.byType(TextBoxCanvasItem),
          matching: find.byType(Column),
        );
        final cardRect = tester.getRect(cardContainer);
        final handleCenter = Offset(
          updatedScreenOrigin.dx + expectedScreenWidth,
          cardRect.center.dy,
        );
        final resizeGesture = await tester.startGesture(handleCenter);
        await resizeGesture.moveBy(const Offset(24, 0));
        await tester.pump();
        final widthAfterAccept = box.width!;
        await resizeGesture.moveBy(const Offset(60, 0));
        await tester.pump();
        await resizeGesture.up();
        await tester.pump();

        expect(
          box.width! - widthAfterAccept,
          closeTo(60.0 / scale, 0.5),
          reason:
              'origin=$updatedScreenOrigin expectedW=$expectedScreenWidth handle=$handleCenter cardRect=$cardRect afterAccept=$widthAfterAccept finalW=${box.width}',
        );
      },
    );

    testWidgets(
      'Finished TextBox drags and resizes 1:1 in doc space at scale=$scale',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final tc = TransformationController(
          Matrix4.diagonal3Values(scale, scale, 1.0),
        );
        addTearDown(tc.dispose);

        final box = DrawnTextBox(
          id: 'tb_done_$scale',
          text: 'Hello zoomed PDF',
          position: const Offset(100, 100),
          color: const Color(0xFF1976D2),
          fontSize: 16.0,
          pageNumber: 1,
          width: 240.0,
          isLatex: false,
        );

        await tester.pumpWidget(
          StatefulBuilder(
            builder: (context, setState) {
              return _wrapZoomed(
                tc: tc,
                child: Positioned(
                  left: box.position.dx,
                  top: box.position.dy,
                  child: TextBoxCanvasItem(
                    textBox: box,
                    transformationController: tc,
                    isEditing: false,
                    onStartEditing: () {},
                    onFinishEditing: () {},
                    onUpdate: (t, pos, fs, w) {
                      setState(() {
                        box.text = t;
                        box.position = pos;
                        box.fontSize = fs;
                        box.width = w;
                      });
                    },
                    onLayoutModificationCommitted: (_, _) {},
                    onDelete: () {},
                  ),
                ),
              );
            },
          ),
        );
        await tester.pump();

        final boxScreenRect = tester.getRect(find.text('Hello zoomed PDF'));
        final dragGesture = await tester.startGesture(boxScreenRect.center);
        await dragGesture.moveBy(const Offset(24, 0));
        await tester.pump();
        final posAfterAccept = box.position;
        await dragGesture.moveBy(const Offset(60, 40));
        await tester.pump();
        await dragGesture.up();
        await tester.pump();

        final moveDeltaDoc = box.position - posAfterAccept;
        expect(moveDeltaDoc.dx, closeTo(60.0 / scale, 0.5));
        expect(moveDeltaDoc.dy, closeTo(40.0 / scale, 0.5));

        // Resize handle sits centered on the right edge.
        final finishedBoxRect = tester.getRect(find.byType(TextBoxCanvasItem));
        final rightEdgeScreen = finishedBoxRect.centerRight;
        final resizeGesture = await tester.startGesture(rightEdgeScreen);
        await resizeGesture.moveBy(const Offset(24, 0));
        await tester.pump();
        final widthAfterAccept = box.width!;
        await resizeGesture.moveBy(const Offset(60, 0));
        await tester.pump();
        await resizeGesture.up();
        await tester.pump();

        expect(
          box.width! - widthAfterAccept,
          closeTo(60.0 / scale, 0.5),
          reason:
              'boxRect=$finishedBoxRect pos=${box.position} afterAccept=$widthAfterAccept finalW=${box.width}',
        );
      },
    );
  }

  testWidgets('ImageCanvasItem drags and resizes 1:1 at scale=2.0',
      (tester) async {
    final tc = TransformationController(Matrix4.diagonal3Values(2.0, 2.0, 1.0));
    addTearDown(tc.dispose);

    final img = DrawnImage(
      id: 'img_zoom',
      imageBytes: testPngBytes,
      position: const Offset(100, 100),
      width: 120,
      height: 80,
      pageNumber: 1,
    );

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          return _wrapZoomed(
            tc: tc,
            child: Positioned(
              left: img.position.dx,
              top: img.position.dy,
              child: ImageCanvasItem(
                image: img,
                isSelected: true,
                transformationController: tc,
                onSelect: () {},
                onDeselect: () {},
                onUpdate: (pos, w, h) {
                  setState(() {
                    img.position = pos;
                    img.width = w;
                    img.height = h;
                  });
                },
                onModificationCommitted: (_, _, _) {},
                onDelete: () {},
              ),
            ),
          );
        },
      ),
    );
    await tester.pump();

    final bodyCenter = MatrixUtils.transformPoint(
      tc.value,
      Offset(img.position.dx + img.width / 2, img.position.dy + img.height / 2),
    );
    final moveGesture = await tester.startGesture(bodyCenter);
    await moveGesture.moveBy(const Offset(24, 0));
    await tester.pump();
    final posAfterAccept = img.position;
    await moveGesture.moveBy(const Offset(60, 40));
    await tester.pump();
    await moveGesture.up();
    await tester.pump();

    expect((img.position - posAfterAccept).dx, closeTo(30.0, 0.5));
    expect((img.position - posAfterAccept).dy, closeTo(20.0, 0.5));

    final handleCenter = MatrixUtils.transformPoint(
      tc.value,
      Offset(img.position.dx + img.width, img.position.dy + img.height),
    );
    final resizeGesture = await tester.startGesture(handleCenter);
    await resizeGesture.moveBy(const Offset(24, 0));
    await tester.pump();
    final widthAfterAccept = img.width;
    await resizeGesture.moveBy(const Offset(60, 0));
    await tester.pump();
    await resizeGesture.up();
    await tester.pump();

    expect(img.width - widthAfterAccept, closeTo(30.0, 0.5));
  });

  testWidgets('ShapeCanvasItem drags and resizes 1:1 at scale=2.0',
      (tester) async {
    final tc = TransformationController(Matrix4.diagonal3Values(2.0, 2.0, 1.0));
    addTearDown(tc.dispose);

    final shape = DrawnShape(
      id: 'shape_zoom',
      type: ShapeType.rectangle,
      start: const Offset(100, 100),
      end: const Offset(220, 180),
      color: const Color(0xFF1976D2),
      strokeWidth: 2.0,
      pageNumber: 1,
    );

    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          final bounds = paddedShapeBounds(shape);
          return _wrapZoomed(
            tc: tc,
            child: Positioned(
              left: bounds.left,
              top: bounds.top,
              width: bounds.width,
              height: bounds.height,
              child: ShapeCanvasItem(
                shape: shape,
                isSelected: true,
                transformationController: tc,
                onSelect: () {},
                onDeselect: () {},
                onUpdate: (s, e) {
                  setState(() {
                    shape.start = s;
                    shape.end = e;
                  });
                },
                onModificationCommitted: (_, _) {},
                onDelete: () {},
              ),
            ),
          );
        },
      ),
    );
    await tester.pump();

    final bodyCenter = MatrixUtils.transformPoint(
      tc.value,
      const Offset(160, 140),
    );
    final moveGesture = await tester.startGesture(bodyCenter);
    await moveGesture.moveBy(const Offset(24, 0));
    await tester.pump();
    final startAfterAccept = shape.start;
    await moveGesture.moveBy(const Offset(60, 40));
    await tester.pump();
    await moveGesture.up();
    await tester.pump();

    expect((shape.start - startAfterAccept).dx, closeTo(30.0, 0.5));
    expect((shape.start - startAfterAccept).dy, closeTo(20.0, 0.5));

    final cornerCenter = MatrixUtils.transformPoint(tc.value, shape.end);
    final resizeGesture = await tester.startGesture(cornerCenter);
    await resizeGesture.moveBy(const Offset(24, 0));
    await tester.pump();
    final endAfterAccept = shape.end;
    await resizeGesture.moveBy(const Offset(60, 0));
    await tester.pump();
    await resizeGesture.up();
    await tester.pump();

    expect((shape.end - endAfterAccept).dx, closeTo(30.0, 0.5));
  });
}
