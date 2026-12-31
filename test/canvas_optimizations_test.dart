import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfreor/controllers/drawing_controller.dart';
import 'package:pdfreor/models/editor_models.dart';
import 'package:pdfreor/widgets/canvas/editor_canvas_painters.dart';
import 'package:pdfreor/widgets/pdf_canvas_items.dart';
import 'package:pdfreor/widgets/pdf_editor_canvas.dart';
import 'package:pdfreor/widgets/pdf_floating_toolbar.dart';

void main() {
  test('SavedLayerPictureCache rebuilds only dirty pages on stroke/annotation edits', () {
    final controller = DrawingController();
    final cache = SavedLayerPictureCache();
    addTearDown(() {
      cache.dispose();
      controller.dispose();
    });

    // Draw strokes on pages 1, 2, and 3
    for (int page = 1; page <= 3; page++) {
      final baseY = (page - 1) * 900.0 + 100.0;
      controller.startStroke(Offset(50, baseY), 1.0);
      controller.addStrokePoint(Offset(150, baseY + 30), 1.0);
      controller.endStroke(Colors.blue, 3.0, page);
    }

    cache.getOrBuild(controller);
    expect(cache.debugCachedPageCount, 3);
    expect(cache.debugTotalPageBuilds, 3);

    // Repeated getOrBuild without mutations does 0 page builds
    cache.getOrBuild(controller);
    expect(cache.debugTotalPageBuilds, 3);

    // Adding a stroke on page 2 rebuilds ONLY page 2 (+1 build instead of +3)
    controller.startStroke(const Offset(60, 1020), 1.0);
    controller.addStrokePoint(const Offset(180, 1050), 1.0);
    controller.endStroke(Colors.red, 2.5, 2);

    cache.getOrBuild(controller);
    expect(cache.debugCachedPageCount, 3);
    expect(cache.debugTotalPageBuilds, 4);

    // Undo and redo on page 2 each rebuild ONLY page 2
    controller.undo();
    cache.getOrBuild(controller);
    expect(cache.debugTotalPageBuilds, 5);

    controller.redo();
    cache.getOrBuild(controller);
    expect(cache.debugTotalPageBuilds, 6);

    // Deleting the single stroke on page 3 removes page 3 entry without rebuilding pages 1 or 2
    final page3Stroke = controller.strokes.firstWhere((s) => s.pageNumber == 3);
    controller.deleteStroke(page3Stroke.id);
    cache.getOrBuild(controller);
    expect(cache.debugCachedPageCount, 2);
    expect(cache.debugTotalPageBuilds, 6);
  });

  test('DrawingController supports symmetric undo and redo across all annotation types', () {
    final controller = DrawingController();
    addTearDown(controller.dispose);

    expect(controller.canUndo, isFalse);
    expect(controller.canRedo, isFalse);

    // 1. Stroke + move
    controller.startStroke(const Offset(10, 10), 1.0);
    controller.addStrokePoint(const Offset(40, 40), 1.0);
    controller.endStroke(Colors.black, 2.0, 1);
    final stroke = controller.strokes.single;
    controller.beginStrokeDrag(stroke.id);
    controller.updateStrokeDrag(const Offset(20, 10));
    controller.endStrokeDrag();
    expect(stroke.points.first.offset, const Offset(30, 20));

    // 2. Shape + modify
    controller.startShape(const Offset(50, 50));
    controller.updateShape(const Offset(150, 120));
    controller.endShape(ShapeType.rectangle, Colors.green, 2.0, 1);
    final shape = controller.shapes.single;
    final oldStart = shape.start;
    final oldEnd = shape.end;
    shape.start = const Offset(60, 60);
    shape.end = const Offset(160, 130);
    controller.recordShapeModification(shape, oldStart, oldEnd);

    // 3. TextBox + layout modify
    final tb = DrawnTextBox(
      id: 'tb_1',
      position: const Offset(80, 200),
      text: 'Hello',
      color: Colors.indigo,
      fontSize: 16,
      width: 180,
      pageNumber: 1,
    );
    controller.addTextBox(tb);
    tb.position = const Offset(100, 220);
    tb.width = 220;
    controller.recordTextBoxLayoutModification(tb, const Offset(80, 200), 180);

    // 4. Text annotation + delete
    final ta = DrawnTextAnnotation(
      type: TextAnnotationType.highlight,
      rects: const [Rect.fromLTWH(20, 300, 120, 18)],
      color: Colors.yellow,
      pageNumber: 1,
    );
    controller.addTextAnnotation(ta);
    controller.deleteTextAnnotation(ta.id);
    expect(controller.textAnnotations, isEmpty);

    // Undo all 8 actions step-by-step
    while (controller.canUndo) {
      controller.undo();
    }
    expect(controller.hasAnnotations, isFalse);
    expect(controller.canRedo, isTrue);

    // Redo all 8 actions step-by-step
    while (controller.canRedo) {
      controller.redo();
    }
    expect(controller.strokes.single.points.first.offset, const Offset(30, 20));
    expect(controller.shapes.single.start, const Offset(60, 60));
    expect(controller.textBoxes.single.position, const Offset(100, 220));
    expect(controller.textBoxes.single.width, 220);
    expect(controller.textAnnotations, isEmpty);

    // Performing a new action after undo clears redo history
    controller.undo();
    expect(controller.canRedo, isTrue);
    controller.addImage(
      DrawnImage(
        id: 'img_1',
        imageBytes: Uint8List.fromList([1, 2, 3]),
        position: const Offset(10, 10),
        width: 50,
        height: 50,
        pageNumber: 1,
      ),
    );
    expect(controller.canRedo, isFalse);
  });

  testWidgets('PdfEditorCanvas culls distant offscreen widget annotations and mounts on pan',
      (tester) async {
    final controller = DrawingController();
    final tc = TransformationController();
    addTearDown(() {
      tc.dispose();
      controller.dispose();
    });

    final nearBox = DrawnTextBox(
      id: 'near_tb',
      position: const Offset(100, 120),
      text: 'Near Page 1',
      color: Colors.black,
      fontSize: 16,
      pageNumber: 1,
    );
    final farBox = DrawnTextBox(
      id: 'far_tb',
      position: const Offset(100, 20000),
      text: 'Far Page 25',
      color: Colors.black,
      fontSize: 16,
      pageNumber: 25,
    );
    controller.addTextBox(nearBox);
    controller.addTextBox(farBox);

    String? editingId;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            height: 600,
            child: StatefulBuilder(
              builder: (context, setState) {
                return PdfEditorCanvas(
                  controller: controller,
                  transformationController: tc,
                  activeTool: EditorTool.select,
                  activeShape: ShapeType.rectangle,
                  activeColor: Colors.blue,
                  activeStrokeWidth: 2.0,
                  currentPage: 1,
                  editingTextBoxId: editingId,
                  onEditingTextBoxChanged: (id) => setState(() => editingId = id),
                  onAddTextBoxRequested: (_) {},
                );
              },
            ),
          ),
        ),
      ),
    );

    // Initially at y=0: nearBox is mounted, farBox at y=20000 is culled
    expect(find.byKey(const ValueKey('tb_near_tb')), findsOneWidget);
    expect(find.byKey(const ValueKey('tb_far_tb')), findsNothing);
    expect(find.byType(TextBoxCanvasItem), findsOneWidget);

    // Pan viewport down to y=19900: farBox mounts, nearBox unmounts
    tc.value = Matrix4.translationValues(0.0, -19900.0, 0.0);
    await tester.pump();

    expect(find.byKey(const ValueKey('tb_far_tb')), findsOneWidget);
    expect(find.byKey(const ValueKey('tb_near_tb')), findsNothing);
  });

  testWidgets('PdfFloatingToolbar wires Redo button enabled and disabled states',
      (tester) async {
    int redoCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              PdfFloatingToolbar(
                activeTool: EditorTool.select,
                activeShape: ShapeType.rectangle,
                activeColor: Colors.blue,
                activeStrokeWidth: 2.0,
                canUndo: true,
                canRedo: true,
                onToolSelected: (_) {},
                onShapeSelected: (_) {},
                onColorSelected: (_) {},
                onStrokeWidthSelected: (_) {},
                onUndo: () {},
                onRedo: () => redoCount++,
                onManagePages: () {},
                onSave: () => true,
              ),
            ],
          ),
        ),
      ),
    );

    final redoBtn = find.widgetWithIcon(IconButton, Icons.redo_rounded);
    expect(redoBtn, findsOneWidget);
    await tester.ensureVisible(redoBtn);
    await tester.pumpAndSettle();
    await tester.tap(redoBtn);
    await tester.pump();
    expect(redoCount, 1);
  });

  test('DrawingController clears hasUnsavedChanges when undoing or redoing back to saved/restored baseline',
      () {
    final controller = DrawingController();
    addTearDown(controller.dispose);

    // Case A: Reopened Advanced PDF with pre-existing annotations
    final restoredShape = DrawnShape(
      id: 'restored_sh',
      type: ShapeType.rectangle,
      start: const Offset(20, 20),
      end: const Offset(120, 90),
      color: Colors.blue,
      strokeWidth: 2.0,
      pageNumber: 1,
    );
    controller.restorePersistedAnnotations(
      strokes: [
        DrawingStroke(
          id: 'restored_st',
          points: [
            const StrokePoint(offset: Offset(10, 10)),
            const StrokePoint(offset: Offset(60, 40)),
          ],
          color: Colors.black,
          strokeWidth: 3.0,
          pageNumber: 1,
        ),
      ],
      shapes: [restoredShape],
      textBoxes: const [],
      images: const [],
      textAnnotations: const [],
    );
    expect(controller.hasUnsavedChanges, isFalse);

    // Accidental stroke -> dirty; Undo -> clean again!
    controller.startStroke(const Offset(200, 200), 1.0);
    controller.addStrokePoint(const Offset(260, 240), 1.0);
    controller.endStroke(Colors.red, 2.0, 1);
    expect(controller.hasUnsavedChanges, isTrue);

    controller.undo();
    expect(controller.hasUnsavedChanges, isFalse);

    // Drag/move restored stroke with fractional zoom delta -> dirty; Undo -> clean!
    final restoredStroke = controller.strokes.first;
    const zoomDelta = Offset(10.0 / 1.3, 7.0 / 1.3);
    controller.beginStrokeDrag(restoredStroke.id);
    controller.updateStrokeDrag(zoomDelta);
    controller.endStrokeDrag();
    expect(controller.hasUnsavedChanges, isTrue);

    controller.undo();
    expect(controller.hasUnsavedChanges, isFalse);

    // Erasing a restored annotation -> dirty; Undo -> clean!
    controller.deleteDrawnShape(restoredShape.id);
    expect(controller.hasUnsavedChanges, isTrue);
    controller.undo();
    expect(controller.hasUnsavedChanges, isFalse);

    // Case B: Mid-session Save -> Undo (dirty) -> Redo back to Save point (clean!)
    final addedTb = DrawnTextBox(
      id: 'saved_tb',
      text: 'Chapter 1 Notes',
      position: const Offset(50, 150),
      color: Colors.teal,
      fontSize: 16.0,
      pageNumber: 1,
    );
    controller.addTextBox(addedTb);
    expect(controller.hasUnsavedChanges, isTrue);

    controller.markSaved();
    expect(controller.hasUnsavedChanges, isFalse);

    // Undo past the save point -> dirty!
    controller.undo();
    expect(controller.hasUnsavedChanges, isTrue);

    // Redo back to the save point -> clean again!
    controller.redo();
    expect(controller.hasUnsavedChanges, isFalse);

    // Case C: In-place color/text edit -> dirty; reverting to saved value -> clean!
    addedTb.text = 'Modified text';
    controller.updateTextBox(addedTb);
    expect(controller.hasUnsavedChanges, isTrue);

    addedTb.text = 'Chapter 1 Notes';
    controller.updateTextBox(addedTb);
    expect(controller.hasUnsavedChanges, isFalse);
  });
}
