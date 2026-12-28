import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfreor/controllers/drawing_controller.dart';
import 'package:pdfreor/models/editor_models.dart';
import 'package:pdfreor/services/atomic_file_store.dart';
import 'package:pdfreor/services/export/pdf_export_geometry.dart';
import 'package:pdfreor/widgets/pdf_editor_canvas.dart';
import 'package:pdfreor/widgets/pdf_floating_toolbar.dart';

void main() {
  test('findShapeOrigPageIndex uses vertical midpoint for cross-page shapes', () {
    const bounds = [
      Rect.fromLTWH(0, 0, 400, 500),
      Rect.fromLTWH(0, 510, 400, 500),
    ];
    // Starts near bottom of page 0, ends deep on page 1 -> midpoint is on page 1
    expect(findShapeOrigPageIndex(bounds, 480, 720), 1);
    // Starts on page 0, ends just across boundary -> midpoint is on page 0
    expect(findShapeOrigPageIndex(bounds, 100, 550), 0);
  });

  test('DrawingController tracks mutationVersion and ignores orphan updateShape', () {
    final controller = DrawingController();
    addTearDown(controller.dispose);

    final v0 = controller.mutationVersion;
    controller.updateShape(const Offset(100, 200));
    expect(controller.activeShapeStart, isNull);
    expect(controller.activeShapeEnd, isNull);
    expect(controller.mutationVersion, v0);

    controller.startShape(const Offset(10, 10));
    controller.updateShape(const Offset(50, 50));
    controller.endShape(ShapeType.rectangle, Colors.blue, 2, 1);
    expect(controller.mutationVersion, greaterThan(v0));
  });

  test('AtomicFileStore.writeBytes skips write when shouldWrite returns false', () async {
    final dir = await Directory.systemTemp.createTemp('pdfreor_atomic_guard_');
    try {
      final target = File(p.join(dir.path, 'thumb.png'));
      await AtomicFileStore.writeBytes(
        target,
        const [1, 2, 3],
        shouldWrite: () => false,
      );
      expect(await target.exists(), isFalse);

      await AtomicFileStore.writeBytes(
        target,
        const [4, 5, 6],
        shouldWrite: () => true,
      );
      expect(await target.exists(), isTrue);
      expect(await target.readAsBytes(), const [4, 5, 6]);
    } finally {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    }
  });

  testWidgets('PdfFloatingToolbar does not show success checkmark when onSave returns false', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Stack(
            children: [
              PdfFloatingToolbar(
                activeTool: EditorTool.pen,
                activeShape: ShapeType.rectangle,
                activeColor: Colors.black,
                activeStrokeWidth: 2.0,
                isStylusDetected: false,
                stylusOnlyMode: false,
                canUndo: false,
                onToolSelected: (_) {},
                onShapeSelected: (_) {},
                onColorSelected: (_) {},
                onStrokeWidthSelected: (_) {},
                onStylusOnlyModeToggled: (_) {},
                onUndo: () {},
                onManagePages: () {},
                onSave: () async => false,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    final saveBtn = find.byIcon(Icons.save_rounded);
    await tester.ensureVisible(saveBtn);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
  });

  testWidgets('One-shot shape banner close button cancels without starting a shape', (tester) async {
    final controller = DrawingController();
    addTearDown(controller.dispose);
    var cancelled = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 500,
            height: 600,
            child: PdfEditorCanvas(
              controller: controller,
              activeTool: EditorTool.select,
              activeShape: ShapeType.rectangle,
              activeColor: Colors.red,
              activeStrokeWidth: 2.0,
              currentPage: 1,
              stylusOnlyMode: false,
              oneShotShape: ShapeType.rectangle,
              onCancelOneShotShape: () => cancelled = true,
              onAddTextBoxRequested: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();

    expect(cancelled, isTrue);
    expect(controller.shapes, isEmpty);
  });
}
